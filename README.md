# Fedora Live ISO for Surface Pro 11 (Snapdragon X Elite, OLED, incl. the 5G SKU)

![Screenshot showing the About section](images/Screenshot-kde.png)

This repository builds a Fedora 45 installer for the Microsoft Surface Pro, 11th Edition with the OLED panel, the
Snapdragon X Elite tablet, including its 5G model. It is for owners of that tablet who want Fedora next to Windows.
The build also takes the LCD model with the Snapdragon X Plus X1P64100, which this project has no unit of; its
owners' reports are in [`docs/lcd.md`](docs/lcd.md). There is no ISO to download: the image contains firmware and
sensor files copied from your own Windows installation, so you build it yourself, on the Surface, in WSL. The build
downloads the kernel, the support package, the sensor libraries and the HDR library, built from this repository's
sources on Fedora's Copr service; a kernel revision of your own builds on the Surface in about an hour.

What you get: Fedora's own kernel rebuilt with the community's Surface Pro 11 patches, a support package with the
device's firmware and settings, the pen daemon, the sensor stack, and Fedora's live ISO remastered with all of it,
for the Workstation or the KDE Plasma Desktop edition. How the pieces fit, and the words the guides use:
[`docs/guide/overview.md`](docs/guide/overview.md).

## Current versions

| Component | Version |
|---|---|
| Fedora | 45 (compose 1.4), Workstation or KDE Plasma Desktop |
| Kernel | Fedora's `kernel-7.3.8-300.fc45`, SP11 revision 1 (`7.3.8-300.sp11.1.fc45.aarch64`) |
| Support RPM (`sp11-surface-support`; the model with 5G takes `sp11-surface-modem` as well, the LCD model `sp11-surface-lcd`) | 4.14 |
| Signed boot image for Secure Boot (`sp11-kernel-secureboot`, optional, built with your own key) | 7.3.8-300.sp11.1.2, with the boot stub `262.1-sp11.1` |
| Pen daemon (`sp11-iptsd`) | 3.1.0-6.sp11 |
| Sensors stack | hexagonrpc 0.5.0-10, libssc 0.4.4-4, iio-sensor-proxy 3.9-3.sp11.3, sp11-sensors 1.17 |
| HDR library (`libdisplay-info`, Fedora's with upstream's DisplayID 2.0 support) | 0.3.0-2.sp11.2 |

## What works

The ✅ rows were confirmed under Workstation on the tested 5G SKU (`Surface_Pro_with_5G_11th_Edition_2077`); the
current versions last passed their device rounds on 2026-12-09 (support 4.14), 2026-12-07 (kernel 7.3.8 revision
1, with Secure Boot on and the root opened by the TPM), 2026-12-02 (sp11-sensors 1.16 with the sensor and HDR
libraries from Copr) and 2026-11-28 (pen daemon 3.1.0-5). The KDE Plasma Desktop edition builds from the same RPMs,
its rows last confirmed on 2026-10-08 with kernel revision 11 (7.2.9); the results by date are in
[`docs/verified.md`](docs/verified.md).

| Feature | Fedora 45 Workstation, Fedora's 7.3.8-300 (sp11.1) |
|---|:-:|
| Boot from the internal NVMe drive | ✅ |
| Encrypted root (LUKS2), the passphrase typed on the Type Cover at the start | ✅ |
| Encrypted root opened by the TPM at the start, with Secure Boot on and a GRUB password | ✅ |
| Display with GPU acceleration | ✅ |
| Backlight (brightness slider) | ✅ |
| HDR on the built-in display (GNOME: Settings, Displays), with the `libdisplay-info` RPM, from kernel 7.3.3 revision 3 | ✅ |
| Wi-Fi | ✅ |
| Bluetooth | ✅ |
| Touchscreen | ✅ |
| Multi-touch (pinch, two-finger scroll) | ✅ |
| Pen | ✅ |
| Speakers | ✅ |
| Microphone | ✅ |
| Keyboard and touchpad | ✅ |
| Battery status | ✅ |
| Power profiles (GNOME: its Power Mode sets the Surface's platform profile) | ✅ |
| USB-C charging and data | ✅ |
| Suspend and resume | ✅ |
| Flatpak | ✅ |
| Windows in the GRUB menu | ✅ |
| Flex Keyboard and Slim Pen 2 pairings shared with Windows | ✅ |
| Sensors: readings from the accelerometer, gyroscope, magnetometer/compass and ambient light sensor (`ssccli`, `monitor-sensor`), with the sensors RPMs | ✅ |
| Sensors: auto-rotation on the desktop, with the sensors RPMs (GNOME: its auto-rotate button, with the keyboard folded back or detached) | ✅ |
| Tablet mode: keyboard and touchpad off while the keyboard is folded back | ✅ |
| Sensors: automatic screen brightness | ✅ |
| GPS on the 5G SKU: the location for applications through GeoClue (GNOME: Location on), with a view of the sky | ✅ |
| 5G modem: mobile data with a nano-SIM (GNOME: Mobile Network), from kernel revision 8 | ✅ |
| Cameras: front and rear (GNOME Snapshot, Firefox) | ✅ |
| Front camera's light while the camera is in use | ✅ |
| IR camera (face login) | ❌ |
| NPU (AI acceleration) | ❌ |

✅: confirmed on the tested unit. ❌: not covered by this project. Notes:

- Secure Boot can be switched on for the installed system with a signing key of your own: Fedora then starts
  through a signed boot image, the kernel runs locked down, and Windows starts from GRUB's menu. The installer
  needs it off, and so does a kernel without a signed image
  ([`docs/guide/secure-boot.md`](docs/guide/secure-boot.md), [`docs/secure-boot.md`](docs/secure-boot.md)).
- Fedora has the tablet's TPM (Microsoft Pluton): `/dev/tpm0` and `/dev/tpmrm0`, the firmware's boot
  measurements, and Windows uses the TPM as before. With Secure Boot on, a key sealed in it opens an encrypted
  root at the start ([`docs/guide/secure-boot.md`](docs/guide/secure-boot.md)). The start takes about 3 s longer
  with the TPM ([`docs/hardware.md`](docs/hardware.md), TPM).
- GPS needs no SIM; near a window the first position came within about a minute, away from windows none in two
  minutes ([`docs/gnss.md`](docs/gnss.md)).
- HDR takes two parts: the kernel's DisplayPort HDR commits and a rebuild of Fedora's `libdisplay-info` that
  reads the panel's HDR data. Switching it blanks the screen for about a second. Under GNOME 51.1 a rotation of
  the tablet switches HDR off again, and a Fedora update of `libdisplay-info` takes the switch away until the
  RPM is rebuilt ([`docs/guide/troubleshooting.md`](docs/guide/troubleshooting.md),
  [`docs/display.md`](docs/display.md)).
- Asleep, the tablet drew 0.25 to 0.32 W through a night with the modem powered, and after a wake mobile data is
  back within 2 s, Wi-Fi in about 13 s, the screen about 1.4 s after the kernel resumes
  ([`docs/sleep.md`](docs/sleep.md), Wake; [`docs/modem.md`](docs/modem.md);
  [`docs/hardware.md`](docs/hardware.md), Wi-Fi).
- GNOME's Settings show the pen in their Graphics Tablets panel: the pressure feel of tip and eraser, the button
  actions, the monitor it maps to and a calibration ([`docs/hardware.md`](docs/hardware.md), Pen).
- Hardware video decoding works: a 720p VP9 clip decoded frame for frame in GStreamer, and H.264 and H.265 clips
  once their colorimetry was relabelled ([`docs/hardware.md`](docs/hardware.md), Video codec).
- USB-C data works with the plug either way round: a USB 3 stick runs at 5000 Mb/s on both ports, turned over as
  well ([`docs/hardware.md`](docs/hardware.md), USB-C data).

## Status and scope

- Unofficial community project, not affiliated with Microsoft, Qualcomm, or Fedora. No warranty.
- Tested only on the 5G OLED SKU. The hardware checks also accept the non-5G OLED SKUs
  (`Surface_Pro_11th_Edition_2076`, `Surface_Pro_11th_Edition_For_Business_2085`), which share the firmware; the
  build gives them the OLED device tree without the modem and leaves the modem's files out of their support RPM.
  No build from one has been reported.
- The X1P64100 LCD model reports the non-5G OLED model's SKU, so the build tells them apart by the chip and the
  panel. It gives the LCD model its own device tree and `sp11-surface-lcd`, which links the GPU shader and the video
  firmware its Windows lacks to Fedora's copies and puts the backlight drivers into the initramfs. Owners of two LCD
  units reported the display, brightness, touch and pen, sensors, audio, cameras, Wi-Fi, Bluetooth, sleep, USB-C
  and hardware video working on images they built from the changes this support comes from
  ([`docs/lcd.md`](docs/lcd.md)).
- Secure Boot must be disabled for the installer: the kernel is a rebuild of Fedora's kernel package and carries
  no Secure Boot signature. An installed system can run with it enabled once you sign a boot image with a key of
  your own
  ([`docs/guide/secure-boot.md`](docs/guide/secure-boot.md)).
- Windows must stay on the device: the build reads the hardware identity, the built-in radio's Bluetooth address,
  the ADSP/CDSP/GPU/video firmware (on the LCD model the GPU shader and the video firmware are Fedora's) and the
  sensor configuration and registry from it. Without the firmware an installed system has no audio, battery
  reporting, GPU acceleration or hardware video decoding.
- The ISO and the firmware and sensors RPMs contain proprietary Qualcomm and Microsoft files copied from your own
  Windows installation. Do not redistribute them; point other people to this repository instead.

## Quick start

Requirements: a Fedora aarch64 distribution in WSL on the Surface, Windows interop (`powershell.exe`), `sudo`
(passwordless for unattended runs), 80 GiB free disk space and internet access. A plain `git clone` is enough: the
build itself fetches the pinned commits of the kernel fork (the submodule `linux-sp11`, about 290 MB) and of the
hexagonrpc fork (the submodule `hexagonrpc`).

Once per unit, export its sensor registry from Windows (one UAC prompt):

```bash
scripts/75-export-sensor-registry.sh
```

Then build. Keep WSL running meanwhile; a kernel that has to be built on the Surface takes about an hour:

```bash
scripts/build-all.sh
```

For the KDE Plasma Desktop image instead of Workstation (the kernel and RPMs are the same and are reused):

```bash
FEDORA_EDITION=KDE-Desktop scripts/build-all.sh
```

The ISO lands in `build/out/`, for example
`Fedora-Workstation-Live-45-1.4-SP11-7.3.8-300.sp11.1.fc45.aarch64.iso` or
`Fedora-KDE-Desktop-Live-45-1.4-SP11-7.3.8-300.sp11.1.fc45.aarch64.iso`, with a `.sha256` beside it. Then
write it to a USB stick and install: [`docs/guide/install.md`](docs/guide/install.md).

## Reporting results

The hardware checks accept the non-5G OLED SKUs, but no build from one has been reported, and this project cannot
test the LCD model. If you build or install on another unit, open an issue with the SKU, the model (OLED or LCD),
the ISO's name, which rows of the table worked, and for anything that did not, the output of
`sudo /usr/libexec/sp11/sp11-diag`. That file names your Bluetooth controller and devices by address; remove them
before posting if you prefer.

## Documentation

Start here:

- [`docs/guide/overview.md`](docs/guide/overview.md): how the build works, and a glossary of the terms used here.
- [`docs/guide/install.md`](docs/guide/install.md): writing the USB, the firmware settings, the installer, the
  first boot.
- [`docs/guide/update.md`](docs/guide/update.md): updating the support RPM and installing a new SP11 kernel.
- [`docs/guide/secure-boot.md`](docs/guide/secure-boot.md): switching Secure Boot on for the installed system,
  with a signing key of your own, and opening an encrypted root with the TPM.
- [`docs/guide/troubleshooting.md`](docs/guide/troubleshooting.md): diagnostics, known limitations, what earlier
  releases fixed.

Building:

- [`docs/guide/build.md`](docs/guide/build.md): requirements, the pipeline, its options, steps and checks.
- [`docs/guide/build-rpms.md`](docs/guide/build-rpms.md): building one set of RPMs alone for an installed system.
- [`docs/guide/sensors.md`](docs/guide/sensors.md): the sensors stack: install, update, check, reset.
- [`docs/guide/bluetooth-pairings.md`](docs/guide/bluetooth-pairings.md): sharing the Flex Keyboard and Slim Pen 2
  pairings with Windows.
- [`docs/guide/new-release.md`](docs/guide/new-release.md): moving to a new Fedora compose or kernel.

Background:

- [`docs/guide/design.md`](docs/guide/design.md): what the scripts decide for you, and why.
- [`docs/guide/support-rpm-history.md`](docs/guide/support-rpm-history.md): what each support RPM version changed.
- [`docs/guide/layout.md`](docs/guide/layout.md): what each file of the repository is.
- [`docs/guide/credits.md`](docs/guide/credits.md): license and credits.

For maintainers: the working notes under `docs/`, indexed in [`docs/README.md`](docs/README.md), hold the verified
facts, measurements and lessons the guides rest on.

## License

GPL-3.0-or-later for the repository's content (`LICENSE`). Everything third-party is downloaded and packaged at
build time. The proprietary firmware and sensor files come from your own Windows installation and never enter the
repository. Details: [`docs/guide/credits.md`](docs/guide/credits.md).
