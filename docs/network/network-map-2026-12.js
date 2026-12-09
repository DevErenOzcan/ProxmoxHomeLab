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
    { group: 'From the desktop', id: 'desktop-host', ok: true, name: 'Desktop → Proxmox host',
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

    { group: 'From the desktop', id: 'desktop-oldhost', ok: false, name: 'Desktop → host at 192.168.1.200',
      pts: DESK_UP, nodes: ['desk','pf'], block: [680,512],
      steps: [[233,700],[660,600]],
      proto: 'any · to 192.168.1.200',
      sum: 'The old route, through the WAN and NAT, is closed so that MGMT is the only way.',
      hops: [
        'Desktop sends to 10.10.10.1: 192.168.1.200 is not on the LAN.',
        'OPNsense, LAN rule 30: <b class="rule">LAN_NET → HOME_LAN · block, logged</b>. Nothing from the LAN reaches the home network, the host\'s .200 included.'
      ] },

    { group: 'From the DMZ', id: 'dmz-host', ok: false, name: 'DMZ → Proxmox host',
      pts: DMZ_UP, nodes: ['podman','pf'], block: [680,512],
      steps: [[599,700],[680,600]],
      proto: 'any · to 10.10.1.2 or 192.168.1.200',
      sum: 'A guest that faces the internet never gets near the host.',
      hops: [
        'centos-podman 10.10.20.10 sends to its gateway 10.10.20.1 on vmbr3.',
        'OPNsense, DMZ rule 20: <b class="rule">DMZ_NET → RFC1918 · block, logged</b>. MGMT, home, LAN and VPN are all private ranges.'
      ] },

    { group: 'From the VPN', id: 'vpn-desktop', ok: true, name: 'VPN laptop → desktop',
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

    { group: 'From the VPN', id: 'vpn-host', ok: false, name: 'VPN laptop → Proxmox host',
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

    { group: 'From the home network', id: 'home-host', ok: true, name: 'Laptop at home → host',
      pts: cat(LAP_IN, R_TO_HOST), nodes: ['lapHome','router','host'],
      steps: [[1005,236],[545,300]],
      proto: 'TCP 22, 8006 · to 192.168.1.200',
      sum: 'At home the laptop is a home device: it reaches the host directly, without OPNsense. Same for any other home device.',
      hops: [
        'Over Wi-Fi or a cable into the home router, which is the home network\'s switch.',
        'Router → nic0 → vmbr0 → host 192.168.1.200. No firewall rule on the way; only pve_firewall rule 20 on the host.'
      ],
      note: 'This is also the way in when OPNsense is down. See "To decide", 1.' },

    { group: 'From the home network', id: 'home-lab', ok: false, name: 'Home network → LAN, DMZ, MGMT',
      pts: LAP_WAN, nodes: ['lapHome','router','fw'], block: [690,440],
      steps: [[1005,236],[655,300]],
      proto: 'any · to 10.10.0.0/16',
      sum: 'The supernet is closed to the home network.',
      hops: [
        'A home device has no route to 10.10.0.0/16; even with one pointing at 192.168.1.201, it ends here.',
        'OPNsense WAN: no rule passes it, <b class="rule">default deny</b>. Only UDP 51820 and the GUI (rule 20) are open on WAN.'
      ] },

    { group: 'From the Proxmox host', id: 'host-internet', ok: true, name: 'Proxmox host → internet',
      pts: [[337,437],[337,343],[545,343],[545,248],[545,208],[600,208],[600,168],[600,100]], nodes: ['host','router','inet'],
      steps: [[337,400],[600,140]],
      proto: 'package updates, NTP, DNS · from 192.168.1.200',
      sum: 'The host does not depend on OPNsense for its own updates.',
      hops: [
        'Host 192.168.1.200 uses its default gateway, the home router 192.168.1.1, over vmbr0 and nic0.',
        'Router NAT to the public IP, out to the internet.'
      ] },

    { group: 'From the desktop', id: 'desktop-internet', ok: true, name: 'Desktop → internet',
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

    { group: 'From the desktop', id: 'desktop-dmz', ok: true, name: 'Desktop → DMZ',
      pts: cat(DESK_UP, [[680,512]], TO_DMZ), nodes: ['desk','pf','podman'],
      steps: [[233,700],[660,600],[599,700]],
      proto: 'TCP 22, 80, 443 · to 10.10.20.10',
      sum: 'Managing and testing the DMZ apps from the desktop.',
      hops: [
        'Desktop sends to 10.10.10.1.',
        'LAN rule 40: <b class="rule">DESKTOP → DMZ_NET · 22, 80, 443 · pass</b>.',
        'Out of DMZ 10.10.20.1 onto vmbr3, to centos-podman.'
      ] },

    { group: 'From the DMZ', id: 'dmz-internet', ok: true, name: 'DMZ → internet',
      pts: cat(DMZ_UP, [[690,512]], WAN_OUT), nodes: ['podman','pf','fw','router','inet'],
      steps: [[599,700],[680,600],[690,380],[600,140]],
      proto: 'any · to a public address',
      sum: 'The DMZ may go out, never in.',
      hops: [
        'centos-podman sends to 10.10.20.1.',
        'DMZ rule 30: <b class="rule">DMZ_NET → any · pass</b> (private ranges already stopped by rule 20).',
        'Outbound NAT to 192.168.1.201, out of WAN.',
        'Home router NAT to the public IP.'
      ] },

    // ---- Every other cell of "Who reaches whom" ----

    { group: 'From the desktop', id: 'desktop-home', ok: false, name: 'Desktop → home devices',
      pts: DESK_UP, nodes: ['desk','pf'], block: [680,512],
      steps: [[233,700],[660,600]],
      proto: 'any · to 192.168.1.0/24',
      sum: 'The lab does not start connections into the home network.',
      hops: [
        'Desktop sends to its gateway 10.10.10.1: 192.168.1.x is not on the LAN.',
        'OPNsense, LAN rule 30: <b class="rule">LAN_NET → HOME_LAN · block, logged</b>. Replies to a home device that connected first are not affected, but home devices cannot connect in (WAN default deny).'
      ] },

    { group: 'From the desktop', id: 'desktop-gui', ok: true, name: 'Desktop → OPNsense GUI',
      pts: DESK_UP, nodes: ['desk','pf','fw'],
      steps: [[233,700],[660,600]],
      proto: 'TCP 443 (web GUI), TCP 22 (SSH) · to 10.10.10.1',
      sum: 'The firewall is managed from the desktop, on its own LAN address.',
      hops: [
        'Desktop opens https://10.10.10.1, the LAN gateway, over vmbr2.',
        'OPNsense, LAN rule 5: <b class="rule">DESKTOP → LAN address · 443, 22 · pass</b>. Any other LAN guest falls through to the default deny.'
      ],
      note: 'Once this works, WAN rule 20 (GUI from home) can go. See "To decide", 2.' },

    { group: 'From the DMZ', id: 'dmz-home', ok: false, name: 'DMZ → home devices',
      pts: DMZ_UP, nodes: ['podman','pf'], block: [680,512],
      steps: [[599,700],[680,600]],
      proto: 'any · to 192.168.1.0/24',
      sum: 'An internet-facing guest never reaches the home network.',
      hops: [
        'centos-podman 10.10.20.10 sends to its gateway 10.10.20.1 on vmbr3.',
        'OPNsense, DMZ rule 20: <b class="rule">DMZ_NET → RFC1918 · block, logged</b>. 192.168.1.0/24 is a private range.'
      ] },

    { group: 'From the DMZ', id: 'dmz-dns', ok: true, name: 'DMZ → DNS on its gateway',
      pts: DMZ_UP, nodes: ['podman','pf'],
      steps: [[599,700],[680,600]],
      proto: 'UDP/TCP 53 · to 10.10.20.1',
      sum: 'The one thing the DMZ may ask the firewall for: name resolution.',
      hops: [
        'centos-podman asks its gateway 10.10.20.1 for DNS.',
        'OPNsense, DMZ rule 10: <b class="rule">DMZ_NET → DMZ address · 53 · pass</b>. It comes before rule 20, so the private-range block does not stop it.'
      ] },

    { group: 'From the DMZ', id: 'dmz-gui', ok: false, name: 'DMZ → OPNsense GUI',
      pts: DMZ_UP, nodes: ['podman','pf'], block: [680,512],
      steps: [[599,700],[680,600]],
      proto: 'TCP 443, 22 · to 10.10.20.1 or any other firewall address',
      sum: 'DNS is open on the gateway, nothing else.',
      hops: [
        'centos-podman opens https://10.10.20.1.',
        'Rule 10 only passes port 53. DMZ rule 20: <b class="rule">DMZ_NET → RFC1918 · block, logged</b>. Every firewall address is private.'
      ] },

    { group: 'From the DMZ', id: 'dmz-desktop', ok: false, name: 'DMZ → desktop',
      pts: DMZ_UP, nodes: ['podman','pf'], block: [680,512],
      steps: [[599,700],[680,600]],
      proto: 'any · to 10.10.10.0/24',
      sum: 'The DMZ cannot start anything towards the LAN. The desktop reaching the DMZ is a different flow, and its replies come back.',
      hops: [
        'centos-podman sends to 10.10.20.1: 10.10.10.11 is not on the DMZ.',
        'OPNsense, DMZ rule 20: <b class="rule">DMZ_NET → RFC1918 · block, logged</b>.'
      ] },

    { group: 'From the DMZ', id: 'dmz-dmz', ok: false, name: 'DMZ guest → another DMZ guest',
      pts: [[599,742],[599,725],[745,725]], nodes: ['podman','zdmz'], block: [745,725],
      steps: [[599,742]],
      proto: 'any · inside 10.10.20.0/24',
      sum: 'Guests on vmbr3 do not see each other. Today there is only one.',
      hops: [
        'vmbr3 is the isolated bridge: a DMZ guest that is taken over cannot reach the next one directly, over the bridge, without the firewall.'
      ],
      note: 'This drawing has one DMZ guest. The rule matters as soon as a second one is added.' },

    { group: 'From the VPN', id: 'vpn-internet', ok: true, name: 'VPN laptop → internet',
      pts: [[892,65],[685,65]], nodes: ['vpn','inet'],
      steps: [[790,65]],
      proto: 'anything not in 10.10.0.0/16',
      sum: 'Split tunnel: only lab traffic goes home, everything else uses the laptop\'s own connection.',
      hops: [
        'WireGuard AllowedIPs is 10.10.0.0/16. Anything else, websites included, goes out over the network the laptop is on, never through the tunnel.'
      ] },

    { group: 'From the VPN', id: 'vpn-home', ok: false, name: 'VPN laptop → home devices',
      pts: VPN_IN, nodes: ['vpn','vtun','inet','router','fw','pf'], block: [690,512],
      steps: [[760,65],[600,140],[690,380],[690,480]],
      proto: 'any · to 192.168.1.0/24',
      sum: 'Not through the tunnel, and not if the tunnel were widened either.',
      hops: [
        '192.168.1.0/24 is not in AllowedIPs, so the laptop does not put it in the tunnel at all.',
        'If AllowedIPs were widened, the packet would come in through the router and WAN rule 10 like any tunnel packet.',
        'wg0 decrypts it; VPN rule 20: <b class="rule">VPN_NET → any · block, logged</b>.'
      ] },

    { group: 'From the VPN', id: 'vpn-gui', ok: false, name: 'VPN laptop → OPNsense GUI',
      pts: VPN_IN, nodes: ['vpn','vtun','inet','router','fw','pf'], block: [690,512],
      steps: [[760,65],[600,140],[690,380],[690,480]],
      proto: 'TCP 443, 22 · to 10.10.30.1 or any other firewall address',
      sum: 'From the VPN the GUI is reached through the desktop.',
      hops: [
        'The laptop sends through the tunnel to the home\'s public IP, UDP 51820.',
        'Home router forwards it to 192.168.1.201; WAN rule 10 lets the tunnel in.',
        'wg0 decrypts it; VPN rule 20: <b class="rule">VPN_NET → any · block, logged</b>. The firewall\'s own addresses are included.'
      ],
      note: 'Instead: RDP to the desktop and open https://10.10.10.1 there.' },

    { group: 'From the VPN', id: 'vpn-dmz', ok: false, name: 'VPN laptop → DMZ',
      pts: VPN_IN, nodes: ['vpn','vtun','inet','router','fw','pf'], block: [690,512],
      steps: [[760,65],[600,140],[690,380],[690,480]],
      proto: 'any · to 10.10.20.0/24',
      sum: 'Closed for now: the DMZ apps are reached through the desktop.',
      hops: [
        'The laptop sends through the tunnel to the home\'s public IP, UDP 51820.',
        'Home router forwards it to 192.168.1.201; WAN rule 10 lets the tunnel in.',
        'wg0 decrypts it; VPN rule 20: <b class="rule">VPN_NET → any · block, logged</b>.'
      ],
      note: 'Opening DMZ :443 to the VPN is "To decide", 3.' },

    { group: 'From the home network', id: 'home-internet', ok: true, name: 'Home device → internet',
      pts: [[160,266],[160,208],[600,208],[600,168],[600,100]], nodes: ['homedev','router','inet'],
      steps: [[160,236],[600,140]],
      proto: 'any · to a public address',
      sum: 'Ordinary home traffic. OPNsense is not on the way.',
      hops: [
        'A home device, or the work-laptop at home, sends to its gateway, the home router 192.168.1.1.',
        'Router NAT to the public IP, out to the internet.'
      ] },

    { group: 'From the home network', id: 'home-home', ok: true, name: 'Home device → home device',
      pts: [[1005,266],[1005,208],[710,208],[490,208],[160,208],[160,266]], nodes: ['lapHome','router','homedev'],
      steps: [[1005,236],[330,208]],
      proto: 'any · inside 192.168.1.0/24',
      sum: 'Devices at home talk to each other directly, through the router\'s switch.',
      hops: [
        'The laptop at home and the other home devices are on the same network, 192.168.1.0/24.',
        'The home router switches the traffic between them. No firewall of the lab sees it.'
      ] },

    { group: 'From the home network', id: 'home-gui', ok: true, name: 'Home device → OPNsense GUI',
      pts: [[1005,266],[1005,208],[710,208],[655,208],[655,248],[655,340],[690,340],[690,414]], nodes: ['lapHome','router','fw'],
      steps: [[1005,236],[655,300]],
      proto: 'TCP 443, 22 · to 192.168.1.201',
      sum: 'Any home device can open the GUI on the WAN address, for now.',
      hops: [
        'The device sends to 192.168.1.201, on its own network: the router switches it over nic0 and vmbr0 to OPNsense\'s WAN.',
        'OPNsense, WAN rule 20: <b class="rule">HOME_LAN → WAN address · 443, 22 · pass</b>.'
      ],
      note: 'Recommended: drop WAN rule 20 once the desktop path works. See "To decide", 2.' },

    { group: 'From the Proxmox host', id: 'host-home', ok: true, name: 'Proxmox host → home devices',
      pts: [[337,437],[337,343],[545,343],[545,248],[545,208],[160,208],[160,266]], nodes: ['host','router','homedev'],
      steps: [[337,400],[330,208]],
      proto: 'any · from 192.168.1.200 to 192.168.1.0/24',
      sum: 'The host is an ordinary home device on vmbr0.',
      hops: [
        'Host 192.168.1.200 sends over vmbr0 and nic0: the destination is on its own network.',
        'The home router switches it to the device. No firewall of the lab is on the way.'
      ] },

    { group: 'From the Proxmox host', id: 'host-gui', ok: true, name: 'Proxmox host → OPNsense GUI',
      pts: [[337,437],[337,343],[545,343],[545,248],[655,248],[655,340],[690,340],[690,414]], nodes: ['host','fw'],
      steps: [[337,400],[655,300]],
      proto: 'TCP 443, 22 · from 192.168.1.200 to 192.168.1.201',
      sum: 'Through the WAN address, as a home device. Not over MGMT.',
      hops: [
        'Host 192.168.1.200 sends to 192.168.1.201 over vmbr0: both are on the home network.',
        'OPNsense, WAN rule 20: <b class="rule">HOME_LAN → WAN address · 443, 22 · pass</b>. The host is in HOME_LAN.'
      ],
      note: 'Physically this stays on vmbr0 inside the server; the drawing shows vmbr0 as the lines under the router. The MGMT address 10.10.1.1 is closed to the host by MGMT rule 10.' },

    { group: 'From the Proxmox host', id: 'host-desktop', ok: false, name: 'Proxmox host → desktop',
      pts: [[396,512],[660,512]], nodes: ['host','pf'], block: [660,512],
      steps: [[430,512]],
      proto: 'any · from 10.10.1.2 to 10.10.10.0/24',
      sum: 'The host answers the desktop but never starts a connection into the lab.',
      hops: [
        'The host\'s route 10.10.0.0/16 via 10.10.1.1 sends it over vmbr1 (MGMT).',
        'OPNsense, MGMT rule 10: <b class="rule">MGMT_NET → any · block</b>. Replies to the desktop\'s own connections still pass.'
      ] },

    { group: 'From the Proxmox host', id: 'host-dmz', ok: false, name: 'Proxmox host → DMZ',
      pts: [[396,512],[660,512]], nodes: ['host','pf'], block: [660,512],
      steps: [[430,512]],
      proto: 'any · from 10.10.1.2 to 10.10.20.0/24',
      sum: 'Same as towards the desktop: nothing starts from the host into the lab.',
      hops: [
        'The host\'s route 10.10.0.0/16 via 10.10.1.1 sends it over vmbr1 (MGMT).',
        'OPNsense, MGMT rule 10: <b class="rule">MGMT_NET → any · block</b>.'
      ] }
  ];

  // Buttons grouped by where a connection starts, in the order of the "Who reaches whom" columns.
  const ORDER = [
    'desktop-internet', 'desktop-home', 'desktop-oldhost', 'desktop-host', 'desktop-gui', 'desktop-dmz',
    'dmz-internet', 'dmz-home', 'dmz-host', 'dmz-dns', 'dmz-gui', 'dmz-desktop', 'dmz-dmz',
    'vpn-internet', 'vpn-home', 'vpn-host', 'vpn-gui', 'vpn-desktop', 'vpn-dmz',
    'home-internet', 'home-home', 'home-host', 'home-gui', 'home-lab',
    'host-internet', 'host-home', 'host-gui', 'host-desktop', 'host-dmz'
  ];
  FLOWS.sort((a, b) => ORDER.indexOf(a.id) - ORDER.indexOf(b.id));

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
