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
        'OPNsense, LAN rule 20: <b class="rule">DESKTOP → MGMT_HOST · 22, 8006 · pass</b>. Any other LAN guest finds no pass rule and ends at the default deny, logged.',
        'pf routes it out of MGMT 10.10.1.1 onto vmbr1, unchanged: source stays 10.10.10.11.',
        'Host 10.10.1.2 answers; its own firewall (pve_firewall) stays off. The reply goes back via the host\'s route 10.10.0.0/16 → 10.10.1.1.'
      ],
      note: 'From the VPN this is the second half: SSH or RDP to the desktop first, then this.' },

    { group: 'From the desktop', id: 'desktop-oldhost', ok: false, name: 'Desktop → host at 192.168.1.200',
      pts: DESK_UP, nodes: ['desk','pf'], block: [680,512],
      steps: [[233,700],[660,600]],
      proto: 'any · to 192.168.1.200',
      sum: 'The old route, through the WAN and NAT, is closed so that MGMT is the only way.',
      hops: [
        'Desktop sends to 10.10.10.1: 192.168.1.200 is not on the LAN.',
        'OPNsense LAN: no rule passes it (rule 40 is for public addresses only), so it ends at the <b class="rule">default deny</b>, logged. Nothing from the LAN reaches the home network, the host\'s .200 included.'
      ] },

    { group: 'From the DMZ', id: 'dmz-host', ok: false, name: 'DMZ → Proxmox host',
      pts: DMZ_UP, nodes: ['podman','pf'], block: [680,512],
      steps: [[599,700],[680,600]],
      proto: 'any · to 10.10.1.2 or 192.168.1.200',
      sum: 'A guest that faces the internet never gets near the host.',
      hops: [
        'centos-podman 10.10.20.10 sends to its gateway 10.10.20.1 on vmbr3.',
        'OPNsense DMZ: only DNS to 10.10.20.1 passes (rule 10), so it ends at the <b class="rule">default deny</b>, logged.'
      ] },

    { group: 'From the VPN', id: 'vpn-desktop', ok: true, name: 'VPN laptop → desktop',
      pts: cat(VPN_IN, [[660,512]], TO_LAN), nodes: ['vpn','vtun','inet','router','fw','pf','desk'],
      steps: [[760,65],[600,140],[690,380],[690,512],[233,700]],
      proto: 'Tunnel: UDP 51820 · inside it TCP 22 (SSH), TCP 3389 (RDP) to 10.10.10.11',
      sum: 'From anywhere to the desktop, then on to the host from there.',
      hops: [
        'The laptop, on any internet connection, sends encrypted WireGuard packets to the home\'s public IP, UDP 51820. AllowedIPs 0.0.0.0/0: full tunnel, all of the laptop\'s traffic goes into it.',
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
        'wg0 decrypts it. Only the desktop is open (VPN rule 10), so it ends at the <b class="rule">default deny</b>, logged.'
      ],
      note: 'Instead: <code>ssh -J ubuntu@10.10.10.11 root@10.10.1.2</code>, or RDP to the desktop and its browser on https://10.10.1.2:8006.' },

    { group: 'From the home network', id: 'home-host', ok: true, name: 'Home device → host',
      pts: cat([[160,266],[160,208]], R_TO_HOST), nodes: ['homedev','lapHome','router','host'],
      extra: [[[1005,266],[1005,208],[545,208]]],
      steps: [[160,236],[545,300],[1005,236,1]],
      proto: 'TCP 22, 8006 · to 192.168.1.200',
      sum: 'Any home device reaches the host directly, without OPNsense. The work-laptop at home is one of them.',
      hops: [
        'A home device, or the work-laptop at home, goes over Wi-Fi or a cable into the home router, which is the home network\'s switch.',
        'Router → nic0 → vmbr0 → host 192.168.1.200. No firewall on the way: OPNsense does not see it and pve_firewall stays off.'
      ],
      note: 'Every home device keeps this way in. It is also the way in when OPNsense is down.' },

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
        'Desktop sends to 10.10.10.1. The name was resolved first by 10.10.10.1 itself, port 53 (LAN rule 50: <b class="rule">LAN_NET → LAN address · 53 · pass</b>); Unbound asks out of WAN.',
        'LAN rule 40: <b class="rule">LAN_NET → ! RFC1918 · pass</b>.',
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
        'LAN rule 30: <b class="rule">DESKTOP → DMZ_NET · 22, 80, 443 · pass</b>.',
        'Out of DMZ 10.10.20.1 onto vmbr3, to centos-podman.'
      ] },

    { group: 'From the DMZ', id: 'dmz-internet', ok: false, name: 'DMZ → internet',
      pts: DMZ_UP, nodes: ['podman','pf'], block: [680,512],
      steps: [[599,700],[680,600]],
      proto: 'any · to a public address',
      sum: 'No egress at all, updates included. Names still resolve: DNS goes to 10.10.20.1.',
      hops: [
        'centos-podman sends to 10.10.20.1.',
        'OPNsense DMZ: rule 10 passes DNS to 10.10.20.1 only, so it ends at the <b class="rule">default deny</b>, logged.'
      ],
      note: 'Updates come through bootc when needed. Revisited with the mail setup.' },

    // ---- Every other source and destination pair ----

    { group: 'From the desktop', id: 'desktop-home', ok: false, name: 'Desktop → home devices',
      pts: DESK_UP, nodes: ['desk','pf'], block: [680,512],
      steps: [[233,700],[660,600]],
      proto: 'any · to 192.168.1.0/24',
      sum: 'The lab does not start connections into the home network.',
      hops: [
        'Desktop sends to its gateway 10.10.10.1: 192.168.1.x is not on the LAN.',
        'OPNsense LAN: no rule passes it (rule 40 is for public addresses only): <b class="rule">default deny</b>, logged. Home devices cannot connect in either (WAN default deny).'
      ] },

    { group: 'From the desktop', id: 'desktop-gui', ok: true, name: 'Desktop → OPNsense GUI',
      pts: DESK_UP, nodes: ['desk','pf','fw'],
      steps: [[233,700],[660,600]],
      proto: 'TCP 443 (web GUI), TCP 22 (SSH) · to 10.10.10.1',
      sum: 'The firewall is managed from the desktop, on its own LAN address.',
      hops: [
        'Desktop opens https://10.10.10.1, the LAN gateway, over vmbr2.',
        'OPNsense, LAN rule 10: <b class="rule">DESKTOP → LAN address · 443, 22 · pass</b>. Any other LAN guest falls through to the default deny.'
      ] },

    { group: 'From the DMZ', id: 'dmz-home', ok: false, name: 'DMZ → home devices',
      pts: DMZ_UP, nodes: ['podman','pf'], block: [680,512],
      steps: [[599,700],[680,600]],
      proto: 'any · to 192.168.1.0/24',
      sum: 'An internet-facing guest never reaches the home network.',
      hops: [
        'centos-podman 10.10.20.10 sends to its gateway 10.10.20.1 on vmbr3.',
        'OPNsense DMZ: only DNS to 10.10.20.1 passes (rule 10), so it ends at the <b class="rule">default deny</b>, logged.'
      ] },


    { group: 'From the DMZ', id: 'dmz-gui', ok: false, name: 'DMZ → OPNsense GUI',
      pts: DMZ_UP, nodes: ['podman','pf'], block: [680,512],
      steps: [[599,700],[680,600]],
      proto: 'TCP 443, 22 · to 10.10.20.1 or any other firewall address',
      sum: 'Every firewall address is private, so the DMZ reaches none of them.',
      hops: [
        'centos-podman opens https://10.10.20.1.',
        'OPNsense DMZ: rule 10 passes DNS (53) to 10.10.20.1 and nothing else; the GUI ports and every other firewall address end at the <b class="rule">default deny</b>, logged.'
      ] },

    { group: 'From the DMZ', id: 'dmz-desktop', ok: false, name: 'DMZ → desktop',
      pts: DMZ_UP, nodes: ['podman','pf'], block: [680,512],
      steps: [[599,700],[680,600]],
      proto: 'any · to 10.10.10.0/24',
      sum: 'The DMZ cannot start anything towards the LAN. The desktop reaching the DMZ is a different flow, and its replies come back.',
      hops: [
        'centos-podman sends to 10.10.20.1: 10.10.10.11 is not on the DMZ.',
        'OPNsense DMZ: only DNS to 10.10.20.1 passes (rule 10): <b class="rule">default deny</b>, logged. Replies to the desktop\'s own connections (LAN 30) still pass.'
      ] },

    { group: 'From the DMZ', id: 'dmz-dmz', ok: false, name: 'DMZ guest → another DMZ guest',
      pts: [[599,742],[599,725],[745,725]], nodes: ['podman','zdmz'], block: [745,725],
      steps: [[599,742]],
      proto: 'any · inside 10.10.20.0/24',
      sum: 'Guests on vmbr3 do not see each other. Today there is only one.',
      hops: [
        'The host\'s guest_isolation rule (nftables, on vmbr3) drops every frame between two guest ports; a guest may only talk to the firewall\'s port. A DMZ guest that is taken over cannot reach the next one without going through OPNsense, where it ends at the DMZ default deny. This is the host\'s job, not OPNsense\'s.'
      ],
      note: 'Today the DMZ has one VM, centos-podman. The rule matters as soon as a second one is added; isolating the containers inside the VM comes later, when apps are installed.' },


    { group: 'From the VPN', id: 'vpn-internet', ok: true, name: 'VPN laptop → internet',
      pts: cat(VPN_IN, WAN_OUT.slice(1)), nodes: ['vpn','vtun','inet','router','fw','pf'],
      steps: [[760,65],[620,140],[690,380],[690,480],[655,300],[578,140]],
      proto: 'Tunnel: UDP 51820 · inside it anything to a public address',
      sum: 'Full tunnel: the laptop reaches the internet through home, and every site sees the home\'s public IP.',
      hops: [
        'The laptop, on any network, sends everything into the tunnel (AllowedIPs 0.0.0.0/0), encrypted, to the home\'s public IP, UDP 51820.',
        'Home router: port forward UDP 51820 → 192.168.1.201.',
        'OPNsense, WAN rule 10: <b class="rule">any → WAN address · UDP 51820 · pass</b>.',
        'wg0 decrypts it: 10.10.30.2 → a public address. VPN rule 20: <b class="rule">VPN_NET → ! RFC1918 · pass</b>.',
        'Source NAT to 192.168.1.201, out of WAN over vmbr0 and nic0.',
        'Home router NAT to the public IP, out to the internet. The answer comes back the same way and into the tunnel.'
      ],
      note: 'DNS too: the laptop\'s WireGuard config names a public DNS server, reached by this same path, not 10.10.30.1.' },

    { group: 'From the VPN', id: 'vpn-home', ok: false, name: 'VPN laptop → home devices',
      pts: VPN_IN, nodes: ['vpn','vtun','inet','router','fw','pf'], block: [690,512],
      steps: [[760,65],[600,140],[690,380],[690,480]],
      proto: 'any · to 192.168.1.0/24',
      sum: 'Into the tunnel like everything else, and stopped after it.',
      hops: [
        'Full tunnel: 192.168.1.0/24 goes into the tunnel too, unless the laptop\'s own local network uses the same range; then it stays local and never reaches home.',
        'Through the router and WAN rule 10 like any tunnel packet.',
        'wg0 decrypts it. Only VPN rule 10 (the desktop) passes, so it ends at the <b class="rule">default deny</b>, logged.'
      ] },

    { group: 'From the VPN', id: 'vpn-gui', ok: false, name: 'VPN laptop → OPNsense GUI',
      pts: VPN_IN, nodes: ['vpn','vtun','inet','router','fw','pf'], block: [690,512],
      steps: [[760,65],[600,140],[690,380],[690,480]],
      proto: 'TCP 443, 22 · to 10.10.30.1 or any other firewall address',
      sum: 'From the VPN the GUI is reached through the desktop.',
      hops: [
        'The laptop sends through the tunnel to the home\'s public IP, UDP 51820.',
        'Home router forwards it to 192.168.1.201; WAN rule 10 lets the tunnel in.',
        'wg0 decrypts it. Only VPN rule 10 (the desktop) passes, so it ends at the <b class="rule">default deny</b>, logged. The firewall\'s own addresses are included.'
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
        'wg0 decrypts it. Only VPN rule 10 (the desktop) passes, so it ends at the <b class="rule">default deny</b>, logged.'
      ],
      note: 'The VPN reaches the desktop only; the DMZ apps are reached through it.' },

    { group: 'From the home network', id: 'home-internet', ok: true, name: 'Home device → internet',
      pts: [[160,266],[160,208],[600,208],[600,168],[600,100]], nodes: ['homedev','lapHome','router','inet'],
      extra: [[[1005,266],[1005,208],[600,208]]],
      steps: [[160,236],[600,140],[1005,236,1]],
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
      pts: [[1005,266],[1005,208],[710,208],[655,208],[655,248],[655,340],[690,340],[690,414]], nodes: ['lapHome','homedev','router','fw'],
      extra: [[[160,266],[160,208],[655,208]]],
      steps: [[1005,236],[655,300],[160,236,1]],
      proto: 'TCP 443, 22 · to 192.168.1.201',
      sum: 'Any home device can open the GUI on the WAN address.',
      hops: [
        'The device sends to 192.168.1.201, on its own network: the router switches it over nic0 and vmbr0 to OPNsense\'s WAN.',
        'OPNsense, WAN rule 20: <b class="rule">HOME_LAN → WAN address · 443, 22 · pass</b>.'
      ],
      note: 'Kept on purpose: any home device may manage the firewall.' },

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
      note: 'Physically this stays on vmbr0 inside the server; the drawing shows vmbr0 as the lines under the router. The MGMT address 10.10.1.1 is closed to the host: MGMT has no pass rule.' },

    { group: 'From the Proxmox host', id: 'host-desktop', ok: false, name: 'Proxmox host → desktop',
      pts: [[396,512],[660,512]], nodes: ['host','pf'], block: [660,512],
      steps: [[430,512]],
      proto: 'any · from 10.10.1.2 to 10.10.10.0/24',
      sum: 'The host answers the desktop but never starts a connection into the lab.',
      hops: [
        'The host\'s route 10.10.0.0/16 via 10.10.1.1 sends it over vmbr1 (MGMT).',
        'OPNsense MGMT has no pass rule: <b class="rule">default deny</b>, logged. Replies to the desktop\'s own connections still pass, they match its state.'
      ] },

    { group: 'From the Proxmox host', id: 'host-dmz', ok: false, name: 'Proxmox host → DMZ',
      pts: [[396,512],[660,512]], nodes: ['host','pf'], block: [660,512],
      steps: [[430,512]],
      proto: 'any · from 10.10.1.2 to 10.10.20.0/24',
      sum: 'Same as towards the desktop: nothing starts from the host into the lab.',
      hops: [
        'The host\'s route 10.10.0.0/16 via 10.10.1.1 sends it over vmbr1 (MGMT).',
        'OPNsense MGMT has no pass rule: <b class="rule">default deny</b>, logged.'
      ] }
  ];

  // Buttons grouped by where a connection starts, then by destination.
  const ORDER = [
    'desktop-internet', 'desktop-home', 'desktop-oldhost', 'desktop-host', 'desktop-gui', 'desktop-dmz',
    'dmz-internet', 'dmz-home', 'dmz-host', 'dmz-gui', 'dmz-desktop', 'dmz-dmz',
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
      // The red dot marks a blocked flow; the word stays only for screen readers and the hover tip.
      if (!f.ok) { b.title = f.name + ' (blocked)'; b.setAttribute('aria-label', b.title); }
      b.innerHTML = '<span class="dot ' + (f.ok ? 'ok' : 'bad') + '"></span>' + f.name;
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
    // Optional side branches that join the main path (no arrowhead of their own).
    (f.extra || []).forEach(pts => {
      const dx = 'M' + pts.map(p => p.join(',')).join(' L');
      layer.appendChild(el('path', { class: 'fp-halo', d: dx }));
      layer.appendChild(el('path', { class: 'fp ' + (f.ok ? 'ok' : 'bad'), d: dx }));
    });
    if (f.block) {
      const [x, y] = f.block, r = 11;
      layer.appendChild(el('circle', { cx: x, cy: y, r: 17, fill: 'var(--panel)', stroke: 'var(--bad)', 'stroke-width': 2 }));
      layer.appendChild(el('path', { class: 'xmark', d: `M${x-r+3},${y-r+3} L${x+r-3},${y+r-3} M${x+r-3},${y-r+3} L${x-r+3},${y+r-3}` }));
    }
    f.steps.forEach((p, i) => {
      const g = el('g', { class: 'badge ' + (f.ok ? 'ok' : 'bad') });
      g.appendChild(el('circle', { cx: p[0], cy: p[1], r: 11 }));
      const t = el('text', { x: p[0], y: p[1] + 4, 'text-anchor': 'middle' }); t.textContent = p[2] || i + 1;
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
