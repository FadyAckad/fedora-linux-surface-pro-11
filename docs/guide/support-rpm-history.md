# Support RPM history

What each version of `sp11-surface-support` changed (`VERSION=` in `scripts/30-build-support-rpm.sh`). Versions 1.1
to 2.1, 2.5, 2.6 and 3.0 onwards were confirmed on the tested unit; 2.2 to 2.4 and 2.7 were verified in the chroot
only, and their changes reached the device with the next version installed there. The device results by date are
in [`docs/verified.md`](../verified.md).

- 1.1: Flatpak works (`kernel.apparmor_restrict_unprivileged_userns=0`).
- 1.3: the Windows Boot Manager entry in GRUB, before UEFI Firmware Settings.
- 1.4: the Bluetooth address in the right byte order.
- 1.5: `sp11-bt-import-pairings` and `sp11-diag` under `/usr/libexec/sp11`.
- 1.6: `sp11-grub-defaults` writes the `/etc/default/grub` policy; dnf excludes the stock kernel packages.
- 1.7: `sp11-diag` lists every Bluetooth device BlueZ knows; license tag GPL-3.0-or-later.
- 1.8: the exclusion covers `kernel-uki-*` too, so an upgrade adds no stock kernel entry.
- 1.9: the exclusion file names the right override, `dnf --setopt=disable_excludes='*'`.
- 2.0: the Adreno microcode in the initramfs (no `failed to load gen70500_sqe.fw`); requires `qcom-firmware`.
- 2.1: a one-time removal of the hidden stock kernel and of boot entries without their kernel image.
- 2.2: that removal works with several SP11 kernels installed.
- 2.3: the ISO build removes the stock kernels, and the one-time removal is gone; only the five firmware files the
  device tree loads are shipped.
- 2.4: GRUB at the panel's 2880x1920 with a 40 pt font; an upgrade applies a changed GRUB policy.
- 2.5: the user-namespace sysctl only on AppArmor kernels; `sp11-diag` reports the LSMs and denials;
  `sp11-selinux-restore` ([`docs/kernel.md`](../kernel.md), SELinux).
- 2.6: `sp11-diag` runs `sp11-sensors-check`.
- 2.7: the microphone's +16 dB gain (`UCM_MIC_GAIN`); `sp11-diag` reports the audio controls.
- 3.0: for the Fedora-based kernel: the stock-kernel exclusion becomes a dnf repository override (local kernel RPMs
  install without an override flag), `scmi-cpufreq` is loaded at boot, the FIPS dracut omission and the
  AppArmor-era sysctl and SELinux restore are gone, and `sp11-diag` gains a section that diffs cleanly between two
  kernels and records `systemd-analyze chid`.
- 3.1: `sp11-diag` reads the audio controls through the card's raw control interface (`amixer -D hw:N`); through
  `amixer -c N` it had found none of them. `sp11-cdsp-check.service` restarted the compute DSP once at boot when it
  ran without answering.
- 3.2: `sp11-cdsp-check` is gone: kernel revision 3 lets the compute DSP wake. `sp11-diag` lists the power-domain
  and interconnect providers still holding their boot-time votes and the devices they wait for.
- 3.3: `sp11-diag` reports the cameras: the camera packages, what the camera drivers bound, the device nodes and
  LEDs, the media graph, `cam -l`, and the kernel's and libcamera's camera messages. Goes with kernel revision 6.
- 3.4: `sp11-diag` takes the media devices as `/dev/media[0-9]*`. Updated installations also have a `/dev/media`
  directory, which the camera section had counted as device nodes and passed to `media-ctl`
  (`Failed to enumerate /dev/media (-21)`).
- 3.5: on the 5G SKU (the build decides by the unit's SKU): GRUB's device tree becomes the 5G tree with the modem
  (in the kernel since 7.2.11 revision 3), ModemManager leaves the modem's QMI port alone (otherwise the shutdown
  waits 45 s and every suspend fails), and a GNSS feed passes the modem's positions to GeoClue while an application
  asks for the exact location, with its SELinux module. Builds for the other SKUs carry none of it.
- 3.6: the GNSS feed pauses across a sleep instead of stopping: with 3.5, after a sleep, GeoClue never reconnected
  to it and used a full CPU core until the application stopped asking.
- 3.7: `sp11-diag` finds SELinux denials. It searched only the kernel's messages, where the audit daemon's denials
  never appear.
- 3.8: the video codec's firmware (`qcvss8380.mbn`), which the kernel requests from 7.2.11 revision 6 on.
- 3.9: on the 5G SKU, ModemManager's quick suspend/resume (a drop-in on its unit): with a kernel from 7.2.11
  revision 9, whose modem keeps its power through a sleep, mobile data is back 2 s after a wake instead of 52 s.
- 3.10: GRUB's console font is smaller (size 32 instead of 40: 150x50 characters instead of 119x39) and built to
  fit GRUB's character cell. With the earlier font the menu and its editor showed no underscores and cut the
  letters' descenders.
- 3.11: a udev rule keeps two clock votes of the audio block held (`78-sp11-speakers.rules`). With kernel 7.3.3
  the speakers could stay silent after a pause in the sound until the sound was stopped and started again;
  `sp11-diag` lists the amplifiers' bus state and the rule's setting
  ([`docs/hardware.md`](../hardware.md), Audio).
- 3.12: Secure Boot for the installed system, optional. `sp11-secureboot` keeps the copies and GRUB entries of
  signed boot images current, through a kernel-install plugin, a block in GRUB's menu and a unit, and `sp11-diag`
  lists its status; without a signed image none of it does anything
  ([`docs/guide/secure-boot.md`](secure-boot.md)).
- 3.13: with Secure Boot on, GRUB's menu is drawn on the firmware's console and has its frame again, where 3.12
  showed question marks. The text stays small ([`docs/secure-boot.md`](../secure-boot.md), GRUB under Secure
  Boot).
- 3.14: with Secure Boot on, a graphical menu names its entries by images, since GRUB loads no font file then:
  the signed kernels, Windows and the firmware settings, with a countdown bar. Escape leads to 3.13's text
  menu.
- 3.15: that menu looks like the usual one: every entry's full title, the frame, the help lines and the
  countdown in the usual font and size, drawn on the tablet at every sync
  (`/usr/libexec/sp11/sp11-secureboot-theme`). The screen is cleared whole before an entry starts: with 3.14
  a black box lay over the menu's middle while Windows started. Python is a requirement on every model now.
- 3.16: the same Secure Boot route with less code. `sp11-secureboot try`, the one start through the signed
  entry with Secure Boot still off, is gone: the guide goes from enrolling the key to switching Secure Boot on.
- 3.17: systemd's early TPM setup (`systemd-tpm2-setup-early.service`) runs only in the initramfs, which on
  Fedora does not carry it. In the root, SELinux refused it a write to systemd's TPM measurement log at every start
  with kernel 7.3.5 revision 2 or later ([`docs/hardware.md`](../hardware.md), TPM).
- 3.18: the live media add no kernel arguments of their own any more: their initramfs starts the audio DSP, as an
  installed system's does, because with kernel 7.3.5 USB-C carries no data without it. On an installed system it
  changes nothing ([`docs/hardware.md`](../hardware.md), The DSP on the live media).
- 3.19: the Windows entry is `--unrestricted`, as Fedora's own entries: with a GRUB password (`grub2-setpassword`)
  Windows starts without it, while the password guards GRUB's editor and command line
  ([`docs/guide/secure-boot.md`](secure-boot.md), 6).
- 3.20: os-prober is switched off (`GRUB_DISABLE_OS_PROBER=true`). From Fedora's os-prober 1.81-13 (2026-11-22)
  it found Windows as well and wrote a second entry of the same name, which asked for the GRUB password; the SP11
  entry is the only one again ([`docs/fedora-media.md`](../fedora-media.md), GRUB image, font and modules).
- 3.21: with Secure Boot on, a poweroff no longer turns into a restart when the TPM refuses systemd's `shutdown`
  measurement (a drop-in for `systemd-pcrphase.service`).
- 3.22: the same for the `final` measurement (`systemd-pcrphase-sysinit.service`), which with 3.21 alone still
  turned a poweroff into a restart after the TPM had failed ([`docs/hardware.md`](../hardware.md), TPM).
- 3.23: on the 5G SKU the GNSS feed runs in an SELinux domain of its own, and GeoClue may connect to that domain
  alone instead of to any unconfined service ([`docs/gnss.md`](../gnss.md)). A first build of 3.23 lacked the
  rule for systemd's notify socket, so the feed's start timed out; the second build was confirmed, and the third,
  which only corrects a comment in its uninstall script, is the one released.
- 3.24: dnf may take the SP11 kernel's packages from its Copr projects (`sp11-kernel` and the test channel
  `sp11-kernel-beta`), which the kernel override otherwise excludes like those of every other repository
  ([`docs/fedora-media.md`](../fedora-media.md), The dnf5 repository override); `sp11-secureboot` names the signed
  image's package by its new name, `sp11-kernel-secureboot`.
- 3.25: the Windows entry's generator keeps `mount`'s warnings out of `grub.cfg`, where an apostrophe made
  `grub2-mkconfig` fail and left the previous menu in place ([`docs/fedora-media.md`](../fedora-media.md), GRUB
  image, font and modules).
- 4.0: the DSP firmware no longer ships in the package. Fedora's `qcom-firmware-extract` copies it from Windows,
  started by `sp11-firmware-extract.service` while it is missing, and a restart during that run waits for it; the
  package recommends the tool and links the DSPs' device-tree images to the names the device tree requests
  ([`docs/hardware.md`](../hardware.md), Firmware).
- 4.1: the Bluetooth address no longer ships in the package. `sp11-bt-apply` derives it on the device, one below
  the UEFI variable `MacAddressEmulationAddress`; `/etc/sp11/bluetooth-address`, created by hand, overrides it
  ([`docs/hardware.md`](../hardware.md), Bluetooth address).
- 4.2: the Wi-Fi interface takes the address Windows gives Wi-Fi, two below `MacAddressEmulationAddress`, in place
  of the chip's placeholder that changed at every start; connections keep Fedora's per-network addresses
  ([`docs/hardware.md`](../hardware.md), Wi-Fi address).
- 4.3: audio runs on Fedora's own topology (`qcom-firmware`) with alsa-ucm-conf's Surface Pro 11 profile, in place
  of ooaklee's topology and profile. The package carries the profile with the amplifier gain at mainline's limit,
  as that topology has no speaker protection, and the topology file for a `qcom-firmware` older than 20261124. The
  speakers are quieter. Their correction filter, which the earlier topology ran in the DSP, runs in PipeWire
  ([`docs/hardware.md`](../hardware.md), Audio).
- 4.4: the Bluetooth address helper is the package's own: a Python script in place of ooaklee's C helper, which
  had no licence and was compiled at build time. It waits for the kernel's notice that the controller's setup has
  ended and sends the address once, where the earlier one repeated the command about once a second until the
  kernel took it ([`docs/hardware.md`](../hardware.md), Bluetooth address).
- 4.5: one support RPM for every SKU. The modem's files (the udev rule, ModemManager's drop-in, the GNSS feed) and
  the selection of the device tree with the modem move into a second package, `sp11-surface-modem`, for the model
  with 5G. It requires `sp11-surface-support`, so asking dnf for it installs both. The boot entries follow it:
  with the package the installed kernels' entries take the tree with the modem, without it the tree without. Up
  to 4.4 the build made one of two packages under the one name, by the unit's SKU
  ([`docs/modem.md`](../modem.md), The package).
- 4.6: nothing changes on the device: every installed file is 4.5's. The packages now build from a source RPM in a
  clean buildroot of the target Fedora release, where the GRUB font, the Wi-Fi board file and the compressed audio
  topology are generated; until 4.5 the build host assembled the files and the spec only wrapped them. The same
  source RPM builds in mock, with `rpmbuild` and on Copr ([`docs/pipeline.md`](../pipeline.md), Versions and
  content pins).
- 4.7: the Wi-Fi board file is written on the device. A helper copies the Surface's entry out of the firmware
  file Fedora's `atheros-firmware` installs, when the support RPM is installed or updated and whenever Fedora
  updates that package. Up to 4.6 the package shipped the file; its content is the same
  ([`docs/hardware.md`](../hardware.md), Wi-Fi).
- 4.8: a cleanup, nothing new on the device. Gone: the handling of the audio DSP blacklist that media before
  3.18 passed (the kernel-install plugin and the first-boot service no longer delete Anaconda's denylist file),
  the Secure Boot tool's test mode, the start limits of the Bluetooth address unit (its helper ends on its own
  within 30 s), a relabel in the modem package's `%postun` that its `%post` already does, and checks of values
  the package generates itself. The GNSS feed drops a fix that arrives before its session is confirmed instead of
  passing it on late. Comments and the package description say what the files do now
  ([`docs/hardware.md`](../hardware.md), Windows in GRUB, for the corrected GRUB versions).
- 4.9: a second cleanup, nothing new on the device. The Secure Boot tool reads its settings from `sp11.env` as the
  other scripts do and asks once for the filesystem mounted at `/boot/efi`; the tool that draws its menu no longer
  checks a font the build has checked; the Windows entry's generator runs without GRUB's script library; the UCM
  expression lives in the matcher file alone. The first boot's initramfs rebuild stays, with its reason stated: it
  brings the package's dracut policy into an initramfs that was built before the package came.
- 4.10: the LCD model (X1P64100). The pipeline chooses the device tree by chip and panel, as that model reports the
  non-5G OLED model's SKU, and the spec builds a third package, `sp11-surface-lcd`, for it: the file that selects
  its tree, links to Fedora's 8380 GPU shader and video firmware, which its Windows lacks, and the backlight drivers
  in the initramfs ([`docs/lcd.md`](../lcd.md)). `sp11-diag` shows the LCD's digitizer too. On the OLED models only
  `sp11-diag` and the reading of the add-ons' files change.
- 4.11: the DSP firmware from the package's own helper instead of Fedora's `qcom-firmware-extract`, which the
  package no longer recommends. `sp11-firmware-extract.service` copies the files from the Windows partition, mounted
  read-only, or without Windows downloads the driver and firmware package for the Surface Pro 11 that Microsoft's
  download page names (617 MB) once a network connection is up, and takes them from it; on the LCD model without the
  8380 GPU shader and video image, which `sp11-surface-lcd` links to Fedora's. The package requires ntfs-3g, curl,
  msitools and xz and owns the files; a system from the ISO keeps the firmware package it has. An upgrade from 3.x
  keeps the files that version carried. A restart waits for the installation of the files, not for the download, and
  a start after an installation cut short anyway or a failed initramfs rebuild finishes it
  ([`docs/hardware.md`](../hardware.md), Firmware).
- 4.12: no comments in the packaged files and scripts; the reasons they gave are in the notes
  ([`docs/README.md`](../README.md)). Nothing else changes, in the modem and LCD packages either.
- 4.13: the firmware helper reads Windows only from the disk that holds `/boot/efi`, so it mounts no USB stick;
  with Windows on another disk it downloads Microsoft's package ([`docs/hardware.md`](../hardware.md), Firmware).
  Every initramfs built after it holds systemd's measurement socket, which the TPM key of
  [`docs/guide/secure-boot.md`](secure-boot.md), 6, needs.
- 4.14: the TPM key of [`docs/guide/secure-boot.md`](secure-boot.md), 6, is enrolled again by itself in a new
  kernel's first start, with the passphrase typed at its prompt: for each kernel the system installs with its
  signed image on a root the TPM opens, the kernel-install plugin records the PCR 9 value of a start through its
  entry (`sp11-secureboot pcr9`), and `sp11-tpm-reenroll.service`, which starts only while that mark exists,
  enrolls the key in the next start the passphrase opened if the TPM's PCR 9 is that value; otherwise it fails
  and names both. The package requires keyutils ([`docs/secure-boot.md`](../secure-boot.md), What it protects).
