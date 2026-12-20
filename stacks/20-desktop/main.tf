# =============================================================================
# 20-desktop - VM 102, the GPU workstation and the controller
# =============================================================================
# q35 + OVMF, no virtual display: the picture comes out of the passed-through
# AMD iGPU, and the laptop's own keyboard, touchpad, camera and Bluetooth are
# handed over too. Once it runs, the laptop's screen and keyboard belong to
# it. The host must be prepared first (bootstrap/proxmox-host, tag gpu).
#
# NEVER apply a change from the desktop that stops or replaces VM 102: the
# run would end with the machine it runs on. Check the plan for
# "must be replaced" / "update in-place" on anything that reboots it, and run
# such a change from another machine.

module "globals" {
  source = "../../modules/globals"
}

locals {
  vm = module.globals.vms.desktop
}

module "desktop" {
  source = "../../modules/proxmox-vm"

  vm_id       = local.vm.id
  name        = local.vm.name
  node        = module.globals.proxmox.node
  description = "Workstation and controller: Bluefin DX bootc image, GPU passthrough. Managed by Terraform (stacks/20-desktop)."
  tags        = ["desktop", "bootc", "passthrough", "terraform"]

  bios = "ovmf"
  # Off: the image's NVIDIA module is signed with Universal Blue's key, which
  # would have to be enrolled by hand at the console on every new VM.
  secure_boot = false

  cores     = 8
  memory_mb = 12 * 1024

  os_image        = var.os_image
  os_disk_size_gb = 60

  data_disks = [
    module.globals.data_disks["desktop/home"],
    module.globals.data_disks["desktop/postgres"],
  ]

  # In the LAN segment, behind the firewall (docs/decisions/0012); it reaches
  # the host as the firewall's WAN address. The MAC is pinned: the image's
  # network profile matches it to set 10.10.10.11.
  networks = [
    { bridge = module.globals.networks.lan.bridge, mac_address = "BC:24:11:B8:0E:F8" },
  ]

  # Function by function, never 06:00 as "All Functions" (docs/decisions/0008):
  # with every function of 06:00 in the VM, vfio resets the whole bridge
  # (00:08.1) and the APU's devices do not come back until the host reboots.
  # 06:00.3 and 06:00.4 are the USB controllers; they stay with the host and
  # single ports go through below.
  #
  # hostpci0: the AMD Cezanne iGPU, the primary display - it drives the panel.
  # hostpci1: the NVIDIA RTX 3050 Ti, which renders on request (PRIME).
  # hostpci2-5: the iGPU's other functions - HD audio (HDMI), the platform
  # security processor, the audio coprocessor, HD audio - so the laptop's own
  # sound reaches the guest.
  #
  # The iGPU cannot be reset (vendor-reset does not cover Cezanne): restarting
  # this VM is fine, but before the iGPU goes to ANOTHER VM, reboot the host.
  hostpci = {
    hostpci0 = { id = "0000:06:00.0", xvga = true }
    hostpci1 = { id = "0000:01:00.0" }
    hostpci2 = { id = "0000:06:00.1" }
    hostpci3 = { id = "0000:06:00.2" }
    hostpci4 = { id = "0000:06:00.5" }
    hostpci5 = { id = "0000:06:00.6" }
  }

  # USB host PORTS, not devices: whatever is plugged in there belongs to the
  # guest. As of 2026-10-03:
  #   1-2    (empty)                  1-3    integrated camera
  #   1-4    MediaTek Bluetooth       3-3    ITE controller (8176)
  #   3-4    ITE controller (8295)    3-2    (empty)
  #   1-1.2  external hub, port 2 (mouse)
  # The ITE devices are the built-in keyboard and touchpad. 1-1.1, the hub's
  # first port, stays with the host since 2026-12-20: the runner phone is
  # plugged in there and is a port of the LAN bridge (docs/decisions/0017,
  # bootstrap/proxmox-host role phone_link).
  usb_ports = ["1-2", "1-3", "1-4", "3-3", "3-4", "3-2", "1-1.2"]

  vga = "none"

  # Off on purpose: a host reboot should not seize the screen and keyboard by
  # itself. After one, start it on the host with `qm start 102`.
  on_boot       = false
  startup_order = 2
}
