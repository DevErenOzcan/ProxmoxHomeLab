# 0008 - GPU passthrough function by function

**Status:** Accepted, 2026-12-06

## Context

The desktop VM drives the laptop's own panel through the AMD Cezanne iGPU
(`06:00.0`) and renders with the RTX 3050 Ti (`01:00.0`). `06:00` is one APU
device with several functions: `.0` the iGPU, `.1` HDMI audio, `.2` the
platform security processor, `.3` and `.4` the two USB controllers (built-in
keyboard, touchpad, camera, Bluetooth, the external ports), `.5`/`.6` audio.

Passing `06:00` as "All Functions" was tried on 2026-12-06, so the USB
devices would follow the VM without listing ports. It failed every time:
with every function of `06:00` in the VM, vfio resets the whole bridge
(`00:08.1`), and the APU's devices do not come back from it. The link drops,
nothing on `06:00` answers, neither in the VM nor on the host, and only a
host reboot brings them back. Turning D3cold off did not change this. Given
function by function, the USB controllers stay with the host, the bridge is
never reset, and the VM comes up every time.

The iGPU cannot be reset between VMs either: vendor-reset does not cover
Cezanne, so a second VM finds it in the state the first one left, and its
amdgpu crashes on it. Restarting the same VM is fine.

## Decision

- `06:00` goes to the VM **function by function**: `.0` (`x-vga`), `.1`,
  `.2`, `.5`, `.6`; plus the RTX 3050 Ti. `06:00.3` and `06:00.4` stay with
  the host.
- USB devices go through as **host ports** (`usb0`-`usb7`, the module's
  `usb_ports`).
- The Terraform module refuses a PCI ID without a function
  (`0000:06:00`), so "All Functions" cannot come back by accident.
- **Before the iGPU goes to another VM, the host reboots.** Restarting the
  VM that has it needs nothing.

Tested on 2026-12-06 with the Bluefin bootc image (desktop, on a test VM):
the panel and HDMI from the iGPU, NVIDIA 620.73 loaded, every reboot clean.

## Consequences

- A USB device on a port that is not passed through stays with the host.
  Moving a device means changing `usb_ports` (and `qm set`, the provider only
  reads back four ports).
- Every boot logs "Cannot reset ... depends on group 19" for `.5`/`.6`:
  expected, it is the USB controller's group staying with the host.
- Switching between desktop VMs (e.g. trying a new one) costs a host reboot,
  which stops every other VM.
