# Update an installed system

Updating the support RPM, installing a new SP11 kernel next to the current one, what dnf does with kernels, and
the `libdisplay-info` rebuild for HDR. The RPMs come from `build/rpms/` after a build
([`docs/guide/build-rpms.md`](build-rpms.md)) or from the ISO the system was installed from, which carries every
RPM it installed under `/sp11/rpms`: kernel, support, iptsd and the sensors stack.

## Support RPM

New support-RPM versions install over the old one. Copy the RPM to Fedora and run:

```bash
sudo dnf upgrade ./sp11-surface-support-<version>-1.fc<release>.aarch64.rpm
```

The model with 5G takes `sp11-surface-modem` as well, from 4.5 on: it holds the modem's files and selects the
device tree with the modem, and it requires the support RPM of its version. Install both in one command:

```bash
sudo dnf install ./sp11-surface-support-<version>-1.fc<release>.aarch64.rpm ./sp11-surface-modem-<version>-1.fc<release>.aarch64.rpm
```

Without it that model starts with the device tree without the modem; the support RPM names the missing package
when it is installed there.

The LCD model takes `sp11-surface-lcd` the same way, from 4.10 on: it selects that model's device tree, links the
GPU shader and the video firmware its Windows lacks to Fedora's copies and puts the backlight drivers into the
initramfs, which it rebuilds when it is first installed ([`docs/lcd.md`](../lcd.md)):

```bash
sudo dnf install ./sp11-surface-support-<version>-1.fc<release>.aarch64.rpm ./sp11-surface-lcd-<version>-1.fc<release>.aarch64.rpm
```

The package regenerates the GRUB menu itself. Upgrading `sp11-iptsd` the same way restarts the pen daemon. Rebuild
the ISO afterwards so new installations get the same version. What each version changed:
[`docs/guide/support-rpm-history.md`](support-rpm-history.md).

From 4.0 on the DSP firmware (audio, battery, USB-C data) is not part of the package. Where its files are missing,
`sp11-firmware-extract.service` copies them from Windows at the next start; the start after that one uses them. A
restart while it installs them waits for it, a few minutes at most. From 4.11 an installation cut short anyway, by a
power loss, is finished at the next start. On a system without Windows (from 4.11) it downloads Microsoft's driver
package for the Surface Pro 11 (617 MB) once a network connection is up and takes the files from it; a restart does
not wait for the download, and the next start begins it again. An upgrade from a 3.x version to 4.11 or later keeps
the files that version installed. Check that the files are there:

```bash
ls /usr/lib/firmware/updates/qcom/x1e80100/microsoft/Denali/qcadsp8380.mbn.xz
```

From 4.11 the package no longer needs Fedora's `qcom-firmware-extract`. Where dnf installed the tool with an earlier
version, this removes it and the packages it brought; the firmware it copied stays:

```bash
sudo dnf remove qcom-firmware-extract
```

## Kernel

A new SP11 kernel installs next to the current one, like Fedora's own kernels. Run this from the directory holding
its packages:

```bash
sudo dnf install ./kernel{,-core,-modules-core,-modules,-modules-extra}-<version>-<release>.sp11.<revision>.fc45.aarch64.rpm
```

The new kernel gets its own boot entry with the Denali DTB and the kernel arguments, and becomes the default; the
previous kernel stays in the GRUB menu. On the model with 5G, `sp11-surface-modem` gives the new entry the device
tree with the modem, on the LCD model `sp11-surface-lcd` that model's tree.

dnf keeps at most three kernels per package name (`installonly_limit`) and removes the oldest one, never the
running one, in the transaction that installs a fourth. Check `df -h /boot` before installing another kernel; each
SP11 kernel takes about 212 MB there. A dracut failure inside the install leaves the new kernel without a boot
entry, and only the transaction's output says so.

With Secure Boot in use ([`docs/guide/secure-boot.md`](secure-boot.md)), add the kernel's signed image to the same
command: `./sp11-kernel-secureboot-<kernel version>-<kernel release>.2.fc45.aarch64.rpm`. A kernel installed without
it is not offered while Secure Boot is on.

Stock Fedora kernels, which lack the SP11 patch set, are hidden from every configured repository (support RPM 3.0),
so `dnf upgrade` leaves the kernel alone until an SP11 build of a newer Fedora kernel is installed from local RPMs.
The override is `/usr/share/dnf5/repos.override.d/90-sp11-kernel.repo`, and `dnf --setopt=disable_excludes='*' ...`
lifts it for one command.

## Sensors stack

The four sensors RPMs are updated together, in one transaction: [`docs/guide/sensors.md`](sensors.md).

## libdisplay-info

HDR on the built-in panel needs a kernel of 7.3.3 revision 3 or later and this rebuild of Fedora's
`libdisplay-info` ([`docs/display.md`](../display.md)). It installs over Fedora's build:

```bash
sudo dnf install ./libdisplay-info-0.3.0-2.sp11.2.fc45.aarch64.rpm
```

Log out and in; Settings, Displays then has the switch `HDR (High Dynamic Range)`. A later Fedora build of the
package replaces the rebuild through `dnf upgrade`, and the switch goes with it until the rebuild is redone on
that build. Back to Fedora's build:

```bash
sudo dnf downgrade libdisplay-info
```

## Cameras

The cameras use Fedora's libcamera, which `dnf upgrade` updates. What they can and cannot do:
[`docs/camera.md`](../camera.md).
