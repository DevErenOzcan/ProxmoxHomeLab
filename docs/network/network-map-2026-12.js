(function () {
  // Points are in the SVG's own coordinates (viewBox 0 0 1200 900), along the drawn links.
  const DESK_UP  = [[233,742],[233,670],[233,630],[660,630],[660,552],[660,512]];
  const DMZ_UP   = [[599,742],[599,670],[599,650],[680,650],[680,552],[680,512]];
  const TO_LAN   = [[660,512],[660,552],[660,630],[233,630],[233,670],[233,742]];
  const TO_DMZ   = [[680,512],[680,552],[680,650],[599,650],[599,670],[599,742]];
  const TO_HOST  = [[660,512],[396,512]];
  const WAN_OUT  = [[690,512],[690,414],[690,340],[655,340],[655,248],[655,208],[600,208],[600,168],[600,100]];
  const VPN_IN   = [[892,65],[600,65],[600,168],[600,208],[655,208],[655,248],[655,340],[690,340],[690,414],[690,512]];
  const LAP_IN   = [[1005,266],[1005,208],[710,208],[600,208]];
  const R_TO_HOST= [[545,208],[545,248],[545,343],[337,343],[337,437]];
  const LAP_WAN  = [[1005,266],[1005,208],[710,208],[655,208],[655,248],[655,340],[690,340],[690,414],[690,474]];
  const cat = (...a) => a.flat();

  const FLOWS = [
    { group: 'Management', id: 'desktop-host', ok: true, name: 'Desktop → Proxmox host',
      pts: cat(DESK_UP, TO_HOST), nodes: ['desk','pf','host'],
      steps: [[233,700],[660,600],[660,512],[430,512]],
      proto: 'TCP 22 (SSH, Ansible) · TCP 8006 (API, web UI) · to 10.10.1.2',
      sum: 'The one way into the host from the lab, over the management network. No NAT: the host sees 10.10.10.11.',
      hops: [
        'Desktop 10.10.10.11 sends to its gateway 10.10.10.1 on vmbr2: 10.10.1.2 is not on the LAN.',
        'OPNsense, LAN rule 10: <b class="rule">DESKTOP → MGMT_HOST · 22, 8006 · pass</b>. Any other LAN guest hits rule 20 and is blocked.',
        'pf routes it out of MGMT 10.10.1.1 onto vmbr1, unchanged: source stays 10.10.10.11.',
        'Host 10.10.1.2 answers after its own check (pve_firewall rule 10). The reply goes back via the host\'s route 10.10.0.0/16 → 10.10.1.1.'
      ],
      note: 'From the VPN this is the second half: SSH or RDP to the desktop first, then this.' },

    { group: 'Management', id: 'desktop-oldhost', ok: false, name: 'Desktop → host at 192.168.1.200',
      pts: DESK_UP, nodes: ['desk','pf'], block: [680,512],
      steps: [[233,700],[660,600]],
      proto: 'any · to 192.168.1.200',
      sum: 'The old route, through the WAN and NAT, is closed so that MGMT is the only way.',
      hops: [
        'Desktop sends to 10.10.10.1: 192.168.1.200 is not on the LAN.',
        'OPNsense, LAN rule 30: <b class="rule">LAN_NET → HOME_LAN · block, logged</b>. Nothing from the LAN reaches the home network, the host\'s .200 included.'
      ] },

    { group: 'Management', id: 'dmz-host', ok: false, name: 'DMZ → Proxmox host',
      pts: DMZ_UP, nodes: ['podman','pf'], block: [680,512],
      steps: [[599,700],[680,600]],
      proto: 'any · to 10.10.1.2 or 192.168.1.200',
      sum: 'A guest that faces the internet never gets near the host.',
      hops: [
        'centos-podman 10.10.20.10 sends to its gateway 10.10.20.1 on vmbr3.',
        'OPNsense, DMZ rule 20: <b class="rule">DMZ_NET → RFC1918 · block, logged</b>. MGMT, home, LAN and VPN are all private ranges.'
      ] },

    { group: 'Remote (VPN)', id: 'vpn-desktop', ok: true, name: 'VPN laptop → desktop',
      pts: cat(VPN_IN, [[660,512]], TO_LAN), nodes: ['vpn','vtun','inet','router','fw','pf','desk'],
      steps: [[760,65],[600,140],[690,380],[690,512],[233,700]],
      proto: 'Tunnel: UDP 51820 · inside it TCP 22 (SSH), TCP 3389 (RDP) to 10.10.10.11',
      sum: 'From anywhere to the desktop, then on to the host from there.',
      hops: [
        'The laptop, on any internet connection, sends encrypted WireGuard packets to the home\'s public IP, UDP 51820. AllowedIPs 10.10.0.0/16: only lab traffic goes into the tunnel.',
        'Home router: port forward UDP 51820 → 192.168.1.201, over nic0 and vmbr0 to OPNsense\'s WAN.',
        'OPNsense, WAN rule 10: <b class="rule">any → WAN address · UDP 51820 · pass</b>.',
        'wg0 decrypts it: the packet is now 10.10.30.2 → 10.10.10.11. VPN rule 10: <b class="rule">VPN_NET → DESKTOP · 22, 3389 · pass</b>.',
        'Out of LAN 10.10.10.1 onto vmbr2, to the desktop.'
      ],
      note: 'The laptop\'s tunnel address 10.10.30.2 is drawn in the VPN box; physically the packets came through the router and the WAN.' },

    { group: 'Remote (VPN)', id: 'vpn-host', ok: false, name: 'VPN laptop → Proxmox host',
      pts: VPN_IN, nodes: ['vpn','vtun','inet','router','fw','pf'], block: [690,512],
      steps: [[760,65],[600,140],[690,380],[690,480]],
      proto: 'any · to 10.10.1.2 or 192.168.1.200',
      sum: 'Not directly: from the VPN the host is reached through the desktop.',
      hops: [
        'The laptop sends through the tunnel to the home\'s public IP, UDP 51820.',
        'Home router forwards it to 192.168.1.201.',
        'WAN rule 10 lets the tunnel in.',
        'wg0 decrypts it; VPN rule 20: <b class="rule">VPN_NET → any · block, logged</b>. Only the desktop (rule 10) is open.'
      ],
      note: 'Instead: <code>ssh -J ubuntu@10.10.10.11 root@10.10.1.2</code>, or RDP to the desktop and its browser on https://10.10.1.2:8006.' },

    { group: 'Home network', id: 'home-host', ok: true, name: 'Laptop at home → host',
      pts: cat(LAP_IN, R_TO_HOST), nodes: ['lapHome','router','host'],
      steps: [[1005,236],[545,300]],
      proto: 'TCP 22, 8006 · to 192.168.1.200',
      sum: 'At home the laptop is a home device: it reaches the host directly, without OPNsense. Same for any other home device.',
      hops: [
        'Over Wi-Fi or a cable into the home router, which is the home network\'s switch.',
        'Router → nic0 → vmbr0 → host 192.168.1.200. No firewall rule on the way; only pve_firewall rule 20 on the host.'
      ],
      note: 'This is also the way in when OPNsense is down. See "To decide", 1.' },

    { group: 'Home network', id: 'home-lab', ok: false, name: 'Home network → LAN, DMZ, MGMT',
      pts: LAP_WAN, nodes: ['lapHome','router','fw'], block: [690,440],
      steps: [[1005,236],[655,300]],
      proto: 'any · to 10.10.0.0/16',
      sum: 'The supernet is closed to the home network.',
      hops: [
        'A home device has no route to 10.10.0.0/16; even with one pointing at 192.168.1.201, it ends here.',
        'OPNsense WAN: no rule passes it, <b class="rule">default deny</b>. Only UDP 51820 and the GUI (rule 20) are open on WAN.'
      ] },

    { group: 'Home network', id: 'host-internet', ok: true, name: 'Proxmox host → internet',
      pts: [[337,437],[337,343],[545,343],[545,248],[545,208],[600,208],[600,168],[600,100]], nodes: ['host','router','inet'],
      steps: [[337,400],[600,140]],
      proto: 'package updates, NTP, DNS · from 192.168.1.200',
      sum: 'The host does not depend on OPNsense for its own updates.',
      hops: [
        'Host 192.168.1.200 uses its default gateway, the home router 192.168.1.1, over vmbr0 and nic0.',
        'Router NAT to the public IP, out to the internet.'
      ] },

    { group: 'Internet and DMZ', id: 'desktop-internet', ok: true, name: 'Desktop → internet',
      pts: cat(DESK_UP, [[690,512]], WAN_OUT), nodes: ['desk','pf','fw','router','inet'],
      steps: [[233,700],[660,600],[690,380],[600,140]],
      proto: 'any · to a public address',
      sum: 'Out through two NATs: OPNsense, then the home router.',
      hops: [
        'Desktop sends to 10.10.10.1.',
        'LAN rule 50: <b class="rule">LAN_NET → ! RFC1918 · pass</b>.',
        'Outbound NAT to 192.168.1.201, out of WAN over vmbr0 and nic0.',
        'Home router NAT to the public IP, out to the internet.'
      ] },

    { group: 'Internet and DMZ', id: 'desktop-dmz', ok: true, name: 'Desktop → DMZ',
      pts: cat(DESK_UP, [[680,512]], TO_DMZ), nodes: ['desk','pf','podman'],
      steps: [[233,700],[660,600],[599,700]],
      proto: 'TCP 22, 80, 443 · to 10.10.20.10',
      sum: 'Managing and testing the DMZ apps from the desktop.',
      hops: [
        'Desktop sends to 10.10.10.1.',
        'LAN rule 40: <b class="rule">DESKTOP → DMZ_NET · 22, 80, 443 · pass</b>.',
        'Out of DMZ 10.10.20.1 onto vmbr3, to centos-podman.'
      ] },

    { group: 'Internet and DMZ', id: 'dmz-internet', ok: true, name: 'DMZ → internet',
      pts: cat(DMZ_UP, [[690,512]], WAN_OUT), nodes: ['podman','pf','fw','router','inet'],
      steps: [[599,700],[680,600],[690,380],[600,140]],
      proto: 'any · to a public address',
      sum: 'The DMZ may go out, never in.',
      hops: [
        'centos-podman sends to 10.10.20.1.',
        'DMZ rule 30: <b class="rule">DMZ_NET → any · pass</b> (private ranges already stopped by rule 20).',
        'Outbound NAT to 192.168.1.201, out of WAN.',
        'Home router NAT to the public IP.'
      ] }
  ];

  const svgNS = 'http://www.w3.org/2000/svg';
  const layer = document.getElementById('flowlayer');
  const picker = document.getElementById('flowpicker');
  const hopsEl = document.getElementById('hops');
  const topo = document.getElementById('topo');
  const el = (n, a) => { const e = document.createElementNS(svgNS, n); for (const k in a) e.setAttribute(k, a[k]); return e; };
  const esc = s => s;

  // picker
  const groups = {};
  FLOWS.forEach(f => { (groups[f.group] = groups[f.group] || []).push(f); });
  Object.keys(groups).forEach(g => {
    const row = document.createElement('div'); row.className = 'flowgroup';
    const lab = document.createElement('span'); lab.textContent = g; row.appendChild(lab);
    groups[g].forEach(f => {
      const b = document.createElement('button'); b.type = 'button'; b.className = 'flowbtn'; b.dataset.flow = f.id;
      b.setAttribute('aria-pressed', 'false');
      b.innerHTML = '<span class="dot ' + (f.ok ? 'ok' : 'bad') + '"></span>' + f.name + (f.ok ? '' : ' (blocked)');
      b.addEventListener('click', () => show(f.id));
      row.appendChild(b);
    });
    picker.appendChild(row);
  });

  function show(id) {
    const f = FLOWS.find(x => x.id === id) || FLOWS[0];
    picker.querySelectorAll('.flowbtn').forEach(b => b.setAttribute('aria-pressed', String(b.dataset.flow === f.id)));
    topo.querySelectorAll('.lit, .lit-bad').forEach(n => n.classList.remove('lit', 'lit-bad'));
    f.nodes.forEach(n => { const s = topo.querySelector('[data-node="' + n + '"]'); if (s) s.classList.add(f.ok ? 'lit' : 'lit-bad'); });
    layer.textContent = '';
    const d = 'M' + f.pts.map(p => p.join(',')).join(' L');
    layer.appendChild(el('path', { class: 'fp-halo', d }));
    layer.appendChild(el('path', { class: 'fp ' + (f.ok ? 'ok' : 'bad'), d, 'marker-end': f.ok ? 'url(#ah-ok)' : '' }));
    if (f.block) {
      const [x, y] = f.block, r = 11;
      layer.appendChild(el('circle', { cx: x, cy: y, r: 17, fill: 'var(--panel)', stroke: 'var(--bad)', 'stroke-width': 2 }));
      layer.appendChild(el('path', { class: 'xmark', d: `M${x-r+3},${y-r+3} L${x+r-3},${y+r-3} M${x+r-3},${y-r+3} L${x-r+3},${y+r-3}` }));
    }
    f.steps.forEach((p, i) => {
      const g = el('g', { class: 'badge ' + (f.ok ? 'ok' : 'bad') });
      g.appendChild(el('circle', { cx: p[0], cy: p[1], r: 11 }));
      const t = el('text', { x: p[0], y: p[1] + 4, 'text-anchor': 'middle' }); t.textContent = i + 1;
      g.appendChild(t); layer.appendChild(g);
    });
    hopsEl.innerHTML =
      '<div class="hop' + (f.ok ? '' : ' bad') + '"><div>' +
      '<span class="verdict ' + (f.ok ? 'ok' : 'bad') + '">' + (f.ok ? 'Allowed' : 'Blocked') + '</span>' +
      '<h3>' + f.name + '</h3><p class="sum">' + f.sum + '</p><p class="proto">' + f.proto + '</p></div>' +
      '<div><ol>' + f.hops.map(h => '<li><span>' + h + '</span></li>').join('') + '</ol>' +
      (f.note ? '<p class="note">' + f.note + '</p>' : '') + '</div></div>';
  }
  show('desktop-host');
})();
