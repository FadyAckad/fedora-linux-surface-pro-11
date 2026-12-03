# Build

Building the ISO on the Surface itself: the requirements, the pipeline and its options, the steps and the checks.
Building one set of RPMs alone, for a system that is already installed: [`docs/guide/build-rpms.md`](build-rpms.md).
What each step does underneath, its caches and the pitfalls: [`docs/pipeline.md`](../pipeline.md).

## Requirements

- A Fedora aarch64 distribution in WSL on the Surface (tested with Fedora 44 and 45).
- Windows interop (`powershell.exe`).
- `sudo`, passwordless for unattended runs.
- 80 GiB free disk space (the kernel's mock buildroot takes about 40).
- Internet access.

Step 00 checks the host and installs the build dependencies.

## Running the pipeline

Before the first ISO on a unit, export its sensor registry and calibration from Windows. The ADSP wrote them under
`DriverData\Qualcomm\fastRPC`, readable only elevated, so the export asks for one UAC prompt. They belong to this
unit; keep them private ([`docs/guide/sensors.md`](sensors.md)):

```bash
scripts/75-export-sensor-registry.sh
```

Then:

```bash
scripts/build-all.sh
```

Steps 00 to 45 skip finished work, and `FORCE=1` rebuilds one of them. Step 50 and the checks always run. The
kernel and the support RPM are downloaded: the project has Copr, Fedora's public build service, build them from
the sources this repository pins. A kernel revision Copr does not have, one of your own for example, is built on
the Surface instead; that takes about an hour, and WSL has to keep running meanwhile, or the build stops and
starts over on the next run. Two settings in `sp11.conf`, also accepted from the environment, select the source
media:

- `FEDORA_TARGET`: which Fedora 45 media to build from.
  - `ga` (default): the Fedora 45 release, `releases/45/`, compose 1.4.
  - `beta`: the Fedora 45 Beta, `releases/test/45_Beta/`, compose 1.3.
  - `nightly`: `development/45/`. It needs `FEDORA_COMPOSE=<stamp>`.

  Only Fedora 45 is supported: the kernel source RPM is pinned per release. A release other than the host's is
  fine: the kernel, `sp11-iptsd` and the sensors libraries are built in `mock` buildroots of the target release.
- `FEDORA_EDITION`: `Workstation` (default), `KDE-Desktop` (the KDE Plasma Desktop edition) or a Fedora spin,
  named as in its ISO file name. The kernel and RPMs are the same for every edition and are reused:
  `FEDORA_EDITION=KDE-Desktop scripts/build-all.sh` downloads the KDE image and remasters it. The KDE image was
  installed on the tested unit on 2026-09-30 ([`docs/verified.md`](../verified.md)). No spin has been tested; step
  50 stops on a spin whose image ships no Firefox for the installer (LXQt and SoaS in 45 Beta,
  [`docs/fedora-media.md`](../fedora-media.md)).

`build/rpms/` holds the RPMs of one Fedora release at a time: copy them elsewhere before building for another
release.

## Steps

1. `scripts/00-setup-host.sh` installs the build dependencies and checks the host.
2. `scripts/05-detect-hardware.sh` reads SKU, chip, panel and Bluetooth address from Windows, checks them against
   the supported models and writes `build/hardware.env`. The chip and the panel tell the OLED models from the LCD
   model, which reports the same SKU, and the SKU tells the 5G model from the others: together they decide the
   device tree of the ISO's menu and of the signed boot image and whether the ISO gets `sp11-surface-modem` or
   `sp11-surface-lcd`.
3. `scripts/10-fetch-sources.sh` downloads and verifies the sources: the Fedora ISO, Fedora's kernel,
   iio-sensor-proxy and libdisplay-info source RPMs (checksums pinned in `sp11.conf`), the audio topology, the
   SP11 patch set (the kernel fork's pinned commit, fetched into the submodule `linux-sp11` without the fork's
   history: about 290 MB, once; a plain `git clone` of this repository is enough), the hexagonrpc fork's pinned
   commit into the submodule `hexagonrpc` the same way and the pinned checkouts (iptsd, OE, libssc), plus the
   runtime packages the live root and the sensors stack need, with dnf.
4. `scripts/12-fetch-copr-rpms.sh` downloads the kernel packages, the support RPM, the sensors stack's
   `hexagonrpc`, `libssc` and `iio-sensor-proxy`, and `libdisplay-info` of the pinned versions from the project's
   Copr repositories into `build/rpms/`, when they have them; it needs no account there. Steps 20, 30, 45 and 47
   then check these packages instead of building them. A package `build/rpms/` already holds stays, and with
   `FORCE=1` the step downloads nothing ([`docs/pipeline.md`](../pipeline.md), Download step).
5. `scripts/20-build-kernel.sh` rebuilds Fedora's kernel source RPM into Fedora's kernel packages, in a mock
   buildroot of the target release, with the patch set, `payload/kernel-local` and the buildid `.sp11.<revision>`,
   unless `build/rpms/` holds the packages of that version; it checks them either way.
   `sp11.conf` pins the content of the declared revision (`KERNEL_SP11_REV_SHA256`): a changed patch set or
   `kernel-local` without a new revision stops the step.
6. `scripts/25-build-secureboot-rpms.sh` runs only with a Secure Boot signing key
   ([`docs/guide/secure-boot.md`](secure-boot.md)); without one it says so and builds nothing. It builds the boot
   stub, packs it with the kernel and the device tree into one signed file and packages that as
   `sp11-kernel-secureboot`, versioned like the kernel, for an installed system; signing asks for the key's
   passphrase. The ISO does not carry it.
7. `scripts/30-build-support-rpm.sh` builds `sp11-surface-support`: the unit that copies the DSP firmware from
   Windows on the device (without Windows, from Microsoft's driver package, which it downloads), the audio profile,
   the Wi-Fi board data, the Bluetooth address service, the boot policy (kernel-install plugin, dracut and module
   settings, the dnf override that keeps stock kernels off the system), the Windows GRUB entry, the first-boot
   service, `sp11-bt-import-pairings`, `sp11-diag`, `sp11-secureboot` and the tool that draws the menu shown while
   Secure Boot is on. From the same spec it builds `sp11-surface-modem`, the package for the model with 5G: the file
   that selects the device tree with the modem, the modem's udev rule, ModemManager's drop-in and the GNSS feed; and
   `sp11-surface-lcd`, the package for the LCD model: the file that selects its device tree, links to Fedora's GPU
   shader and video firmware, which that model's Windows lacks, and the backlight drivers in the initramfs
   ([`docs/lcd.md`](../lcd.md)). Both require `sp11-surface-support`, and all three come out of every build. The
   step packs the payload into a source RPM and rebuilds that in a mock buildroot of the target release, where the
   GRUB font and the compressed audio topology are generated; it reads none of the unit's data. The step rebuilds
   when its `VERSION=` or the target Fedora release changes, refuses to rebuild the same version from a changed
   payload (the downloaded package's version included: a payload of your own needs a new `VERSION=`), and then runs
   step 35 (see Checks) when a live root is there.
8. `scripts/32-build-firmware-rpm.sh` builds the DSP and GPU firmware package from this host's Windows, or without
   its DriverStore from Microsoft's driver package for the Surface Pro 11, which it downloads (617 MB, checksum
   pinned): Fedora's `qcom-firmware-extract`, unmodified, builds it. The ISO carries it, and step 36 installs it
   first. On the LCD model it holds no GPU shader or video firmware: `sp11-surface-lcd` supplies them.
9. `scripts/40-build-iptsd-rpm.sh` builds `sp11-iptsd`: pinned upstream iptsd with ooaklee's Surface Pro 11
   integration.
10. `scripts/45-build-sensors-rpms.sh` builds the sensors stack: `hexagonrpc`, `libssc` and the SSC-enabled
   `iio-sensor-proxy` in a mock buildroot of the target release, and `sp11-sensors` from this unit's registry
   export (step 75) and the Windows sensor configuration. The step runs step 46 when a live root is there.
11. `scripts/47-build-libdisplay-info-rpm.sh` rebuilds Fedora's `libdisplay-info` in a mock buildroot of the
   target release with the upstream commits that read the panel's HDR data
   ([`docs/display.md`](../display.md)), compares the result with Fedora's own build and runs step 48 when a
   live root is there.
12. `scripts/50-build-iso.sh` builds the ISO: it replaces the live root's stock kernel packages with the SP11
    build of the same packages, installs the support, firmware, iptsd and sensors RPMs, builds the live initramfs,
    adds the device tree, the kernel arguments and the console font to Fedora's own live GRUB menu, then
    assembles the ISO and implants the media-check checksum. The result is, for example,
    `build/out/Fedora-Workstation-Live-45-1.4-SP11-7.3.6-300.sp11.2.fc45.aarch64.iso`, plus `.sha256`.

## Checks

`build-all.sh` runs the steps above and then `scripts/35-verify-support-rpm.sh`,
`scripts/46-verify-sensors-rpms.sh` and `scripts/48-verify-libdisplay-info-rpm.sh`.
`scripts/26-verify-secureboot-rpms.sh`, `scripts/36-verify-kernel-install.sh` and `scripts/60-verify-rootfs.sh`
run by hand. Each check works in an
overlay of the live root that step 50 extracts, so it never touches the host. What each one installs and asserts
is in [`docs/pipeline.md`](../pipeline.md).

- Step 35 installs the support RPM the two ways it reaches a machine, with its scriptlets over the version the live
  root carries, as `dnf upgrade` does, and without them, as step 50 does, and checks the GRUB policy and the
  repository override on the result. `SUPPORT_PREVIOUS_RPM=<rpm>` first installs an earlier build, for a real
  upgrade. It installs the packages the unit takes and, with scriptlets, removes and installs `sp11-surface-modem`
  once, so both sets are checked.
- Step 46 installs the sensors RPMs with their scriptlets and checks the result. `SENSORS_PREVIOUS_RPMS=<rpms>`
  adds an upgrade from an earlier release.
- Step 36 is for kernel RPMs built for an existing installation. It installs them next to the live root's kernel as
  `dnf install` does, then the support RPM, and checks the boot entries, the initramfs, the GRUB default and menu,
  and that removing the new kernel puts the previous one back.
- Step 26 is for the signed boot image. It installs the support RPM, the kernel and the image's package together
  and checks the copies on the ESP, GRUB's entries and the menu, through a changed initramfs and the kernel's
  removal.
- Step 60 is optional and checks the root that step 50 left behind: packages and binaries, the installer and its
  viewer, the firmware, the SP11 kernel in place of the stock one, the sensors stack and the boot configuration an
  installation would get.
