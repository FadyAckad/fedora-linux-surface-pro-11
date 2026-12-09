# Hardware-verified status
What has been confirmed on the tested unit, by date and package version: the packages installed, what was checked,
the result. "The kernel RPMs" are the package family `docs/kernel.md` describes; "the feature table" is
`README.md`'s; "by hand (owner)" is the owner's check of the feature table's rows in use.

## The standard checks

From 7.2.11 revision 1 on, every kernel round confirmed this set unless its entry says otherwise:

- the boot entry with the unit's device tree and the SP11 arguments, SELinux `Enforcing`;
- the speaker stage with VI+CPS feedback at every playback (up to support 4.2; from 4.3, whose topology has no
  feedback, both amplifiers' stream setup and no fault line), the QSPI touch path;
- both DSPs over FastRPC (the CDSP again in a second boot), no provider waiting for `sync_state`; the crypto
  engine's node disabled and no `-qce` algorithm (up to 7.2.15: its two hashes);
- the three cameras listed and the front camera's light;
- the five sensors' readings and the proxy's orientation, light and compass;
- a deep sleep and resume; the bound devices and the kinds of kernel warning those of the previous revision.

Lines the rounds keep seeing without a known effect: the ADSP's `Handover signaled` lines while a sensor stream is
open; from 7.2.11, in boots with sleeps, `IRQ: set affinity failed`, a PHY's hwmon PM ordering warning and the
Surface hub's unhandled event; from 7.3.3 `Timeout waiting for L2 entry` from the Wi-Fi link at each suspend
(`docs/sleep.md`), the QRTR pair `failed to announce new service` and `failed while handling packet from 7:-2` at a
resume, and the audio probe's `CMD timeout for [1001021]`.

## Earlier rounds (2026-09-13 to 2026-11-06)

One entry per round; the facts each established live in the topic notes.

- 2026-09-13/14: Fedora 44 GA Workstation, support 1.7, `sp11-iptsd` 3.1.0-2.sp11: boot, install, display with GPU
  acceleration, Wi-Fi, Bluetooth, touch, pen, audio, battery, Flatpak, the Windows entry in GRUB, the shared
  pairings, `sp11-diag`; suspend and resume on 2026-09-17.
- 2026-09-16: Fedora 45 Beta 1.3 Workstation on a LUKS root, support 2.0 and 2.1: the media installs;
  `dnf upgrade --refresh` adds no stock kernel once `kernel-uki-*` is excluded (1.8).
- 2026-09-17 and 18: `kernel-sp11` 7.2.5 v23, then v23.1 with Fedora's LSM stack and support 2.5: speakers,
  microphone, keyboard, touchpad, brightness, multi-touch (owner); SELinux enforcing after the restore of
  2026-09-19.
- 2026-09-19 to 22: the sensors stack (sp11-sensors 1.9, then 1.10) and `kernel-sp11` v23.2 (the POS switch): all
  five sensors, `monitor-sensor`, GNOME's auto-rotation; a fresh install from the ISO of 2026-09-22 with the stack
  active from the first boot (owner).
- 2026-09-23: Fedora's kernel `7.2.5-300.sp11.1` with support 3.0: the ADSP on Linux's firmware, the microphone at
  about -22 dBFS, a deep suspend; the CDSP never wakes from its first sleep. Revision 2 (CDSP boot order) with
  support 3.1: no change.
- 2026-09-24: revision 3 (the video clock controller and the crypto engine): all 20 providers synced, the CDSP
  answers after idle and after a suspend (`docs/kernel.md`, Sync state); its AES self-tests fail, so revision 4
  keeps the hashes. A fresh install from the revision-4 ISO (support 3.2, sp11-sensors 1.10): the feature table of
  the time (owner), automatic brightness, tablet mode, the power modes and USB-C for the first time.
- 2026-09-25: revision 5 (7.2.7): both speakers with `VI+CPS feedback accepted` at every playback, the touch
  controller in QSPI mode, a deep suspend (owner).
- 2026-09-26 to 28: revisions 6 to 9 (7.2.7) with support 3.3, the cameras: front and rear camera in GNOME Snapshot
  and Firefox, also after a suspend (owner); the front camera's light; revision 8's frame length and revision 9's
  pixel rate as designed (`docs/camera.md`).
- 2026-09-29: support 3.4: `sp11-diag` counts 48 media nodes and no longer passes `/dev/media` to `media-ctl`.
- 2026-09-30 and 10-01: the KDE Plasma Desktop ISO (revision 9, support 3.4, sp11-sensors 1.10) installed from its
  second build: the whole feature table under Plasma (owner). The first build's installer drew corrupted in
  slitherer; the viewer is Firefox since.
- 2026-10-02 to 05: revision 10 (7.2.8) with Fedora's libcamera on KDE: an 8.5-hour deep sleep, the three cameras on
  `uncalibrated.yaml`, the whole feature table (owner); auto-rotation sometimes stopped after a wake (libssc).
- 2026-10-07: libssc 0.4.4-3: twenty claim-and-release cycles without CPU time, 52 minutes with 1 s of CPU after a
  reboot and a sleep (owner).
- 2026-10-08: iio-sensor-proxy 3.9-3.sp11.2 with sp11-sensors 1.11: 20 sleeps in one boot without an ADSP signal;
  1.12 the same evening: 15 quick wakes with the daemon running. Revision 11 (7.2.9) on KDE: the full check set,
  both PS8830 retimers bound, the whole feature table (owner).
- 2026-10-19: a fresh install from the 45 Beta 1.3 media with `7.2.11-300.sp11.1` (the restarted count), support
  3.4, iptsd 3.1.0-3, hexagonrpc 0.5.0-8, libssc 0.4.4-3, iio-sensor-proxy 3.9-3.sp11.2, sp11-sensors 1.12 and
  Fedora's libcamera: the standard checks, four deep sleeps, the whole feature table with the speakers' level and
  balance (owner).
- 2026-10-22: 7.2.11 revision 2 (the battery-driver fixes): the battery's `capacity`, UPower's `on-battery` at once
  on unplugging a USB-C charger; every row (owner). Not covered: the Surface charger and a full battery.
- 2026-10-23: revision 3 (the 5G device tree) with support 3.5 and 3.6: the modem on PCIe 5, `wwan0qmi0` ignored by
  ModemManager, GPS through GeoClue near a window, deep sleeps without a refused suspend; with 3.6 the feed paused
  and resumed across a sleep (`docs/gnss.md`).
- 2026-10-23 and 24: sp11-sensors 1.13 to 1.15 and support 3.7: GeoClue's locations with a heading, no denial for
  GeoClue (1.13) or the proxy (1.15, `docs/sensors.md`); every row of the Workstation column (owner).
- 2026-10-27 and 28: revisions 4 and 5 (deep sleep): the PCIe devices in D3hot and `ddr` counting in a sleep;
  revision 4's night at 1.40 W after a refused suspend, revision 5's 8 hours at 0.33 W (`docs/sleep.md`); every row
  (owner).
- 2026-10-28 and 29: revisions 6 and 7 (GPU fixes, the video codec) with support 3.8: no GPU hang after a sleep;
  hardware decoding of VP9, H.264 and H.265 (`docs/hardware.md`, Video codec); by hand (owner). Revision 6's clock
  `sync_state` series left a provider waiting and was dropped (`docs/kernel-patches.md`).
- 2026-10-29: revision 8 (the modem's MBIM data channels): mobile data over `wwan0`, IPv4 and IPv6, back 52 s after
  a wake; every row (owner).
- 2026-10-31 and 11-01: revisions 9 to 13 (the modem powered through a sleep, Wi-Fi's country across it) with a
  drop-in for ModemManager's quick resume: mobile data back 2 s after a wake, a night at 0.32 W; with revision 13
  the country set before the first scan after a wake and Wi-Fi online after 13 s (`docs/hardware.md`, Wi-Fi).
  Support 3.9 packaged the drop-in (2026-11-01).
- 2026-11-02: 7.2.14 revision 1 (the rebase), then revision 2 with `sp11-iptsd` 3.1.0-4 (the wake): the panel on
  0.05 s after the suspend exit instead of 1.3 s, the kernel's resume 1.4 s instead of 2.6 s (`docs/sleep.md`,
  Wake); the night of 11-03 at 0.32 W; by hand (owner).
- 2026-11-03: 7.2.15 revision 1 (the reversed USB-C plug): a USB 3 stick at 5000 Mb/s either way round on both
  ports. A fresh install from the Fedora 45 release media 1.4 with it, support 3.9, iptsd 3.1.0-4 and sp11-sensors
  1.15: the standard checks, the pairings, the live session and the feature table's rows but Flatpak, the Windows
  entry and USB-C (owner); `cam` needs `libcamera-tools`.
- 2026-11-06: 7.2.15 revision 2 (the QRTR probe deadlock): fourteen boots in a row through the initqueue in at most
  7.1 s, where three of twenty had sat 212 s; the standard checks.

## Kernel 7.3.3 revision 1: the first 7.3 kernel (2026-11-08)

- Installed: the kernel RPMs `7.3.3-300.sp11.1.fc45` (the rebase onto 7.3, the crypto engine's node disabled) next
  to 7.2.15 revision 2.
- Confirmed: the standard checks; the microphone at its normal pitch; Wi-Fi and mobile data after a wake; mobile
  data and GNSS fixes in GNOME Maps (owner).
- Found: a suspend started with the cover open ended after 2 s, woken by the cover switch; new in the kernel log:
  `Timeout waiting for L2 entry`, one SoundWire `bus clsh detected`, the QRTR `failed to announce new service`
  lines.

## Kernel 7.3.3 revision 2: the cover switch's wake path (2026-11-09)

- Installed: `7.3.3-300.sp11.2.fc45` (0089, the GPIO wake interrupts kept off the PDC).
- Confirmed: a suspend with the cover open held 68 s and the power key woke it, one with the cover closed 78 s;
  Wi-Fi and mobile data after both; the speakers' feedback, the QSPI touch path, the CDSP; a night of 8 h at 0.25 W,
  the memory asleep 27112 of 28883 s, no wake. By hand (owner): the rows in use, a USB 3 stick both ways round.
- Found: opening the cover no longer woke the tablet; the power key did (`docs/sleep.md`).

## Support RPM 3.10: the GRUB console font (2026-11-10)

- Installed: 3.10 over 3.9 under 7.3.3 revision 2; two files changed: the font, and `sp11-bt-set-addr` as the Fedora
  45 host compiles it (`docs/pipeline.md`, Versions and content pins).
- Confirmed: the package's font in `/boot/grub2/fonts`, named by `loadfont`; the Bluetooth address set as before. By
  hand (owner): every underscore and letter complete at size 32 in the menu and its editor.

## Kernel 7.3.3 revision 3 and libdisplay-info 0.3.0-2.sp11.1: HDR (2026-11-12)

- Installed: `7.3.3-300.sp11.3.fc45` (0090–0111, the DisplayPort HDR series) and `libdisplay-info`
  `0.3.0-2.sp11.1.fc45` over Fedora's, under mutter 51.1.
- Confirmed: `max bpc`, `Colorspace` and `HDR_OUTPUT_METADATA` on eDP-1, DP-1 and DP-2, mutter listing `bt2100`; HDR
  on (`BT2020_RGB`, the PQ metadata, a 30-bit plane, four 8.1 Gbit/s lanes); nine switches between SDR and HDR,
  seven suspends with HDR on, no DisplayPort, DPU or panel error in five boots (`docs/display.md`). The standard
  checks, eight deep suspends, 8 hours asleep with HDR on at 0.31 W. By hand (owner): the rows in use, the cameras,
  and in HDR the brightness keys, colours, a screenshot and Night Light; no external display.
- Found: a rotation switches HDR off (mutter 51.1); one suspend of ten refused by the Surface Aggregator's hub and
  slept in `s2idle` (`docs/sleep.md`); a GPU hang at login in one of five boots, recovered
  (`docs/display.md`, Known issues).

## Kernel 7.3.3 revision 4: no mode set for a gamma table (2026-11-13)

- Installed: `7.3.3-300.sp11.4.fc45` (0112–0114, the DSPPs reserved with every mode set).
- Recorded over three boots, 50 samples a second from before gdm's start: revision 3 with HDR off two mode sets
  before the login screen settled; revision 4 none with HDR off, one at a login into HDR (`docs/display.md`).
- Confirmed: mutter's gamma table an identity ramp, no CTM; a blanked lock screen, three suspends and an HDR switch
  with the picture back; the standard checks but for `sync_state` in one boot (below); 8.9 hours asleep with HDR on
  at 0.28 W, one wake 35 minutes in without a key press (`docs/sleep.md`). By hand (owner): Night Light, no flashing
  picture at boot or logout.
- Found: one boot without the modem, its PCIe link not up at the probe, and five providers waiting for `sync_state`
  (`docs/modem.md`, The link at boot); after an HDR session the login screen at the backlight's maximum, and the GPU
  hang at login once more (`docs/display.md`, Known issues).

## Support RPM 3.11: the speakers' clock votes (2026-11-15)

- Installed: 3.11 over 3.10 under 7.3.3 revision 4 (`78-sp11-speakers.rules`, `sp11-diag`).
- Confirmed: the LPASS pin controller `on` and `active`, both amplifiers `Attached`; six boots (63 playbacks, 80
  device opens, four sleeps) without the bus clash, parity or PA fault lines; a night of 11.8 hours at 0.26 W
  (`docs/hardware.md`, Audio). By hand (owner): each speaker's test tone; no silence in two days of use.

## The modem's link at boot: a check kit (2026-11-14 to 16)

- No package: a service that probes PCIe 5's controller again in a boot without the modem, under 7.3.3 revision 4.
- With the probe at the service's start the modem came up in one of three such boots; with the probe once TLMM 151
  reads low, in 25 boots the link was up at the first probe in 23 and at the service's probe in the other two
  (`docs/modem.md`, The link at boot).

## Kernel 7.3.3 revision 5: the modem's controller probed again (2026-11-16)

- Installed: `7.3.3-300.sp11.5.fc45` (0115 and 0116: PCIe 5 probed again once the modem asserts WAKE#), the check
  kit removed.
- Confirmed: the standard checks; the link at the first probe, TLMM 151 an input with a pull-up; Wi-Fi and mobile
  data around a deep sleep. By hand (owner): the round's checks.
- To 2026-11-19: the link at the first probe in 23 of 24 boots; in the 24th the second probe brought the modem up
  8.1 s after the kernel's start. No new kind of error.

## Kernel 7.3.5 revision 1: the rebase onto 7.3.5 (2026-11-19)

- Installed: `7.3.5-300.sp11.1.fc45` (the rebase, the audio patch on 7.3.4's fixes) under support 3.11.
- Confirmed: the standard checks but for the front camera's light and the crypto node (both device trees revision
  5's byte for byte); the three PCIe links at the first probe; `/dev/fastrpc-adsp` and `/dev/fastrpc-cdsp`; no
  buffer unmap refused by the audio DSP, a microphone recording; a deep sleep entered by closing the cover ended on
  opening it (`gpio_keys`); no new kind of kernel warning or journal error. By hand (owner): the round's checks.

## Secure Boot: support 3.12 to 3.16 and the signed boot image (2026-11-21 and 22)

- Installed: support 3.12 and `sp11-kernel-secureboot-7.3.5-300.sp11.1.fc45.aarch64` 1-1 under 7.3.5 revision 1, the
  owner's key enrolled in shim's list the day before; 3.13 to 3.16 by `dnf upgrade`.
- Confirmed with 3.12 and Secure Boot on (`Microsoft & 3rd party CA`): two starts through the signed entry
  (`ACTIVE`, lockdown `integrity`); a deep sleep; mobile data; no module refused, lockdown lines for hibernation
  only. Not part of the round: the standard checks.
- The menu (owner): with 3.12 in GRUB's small built-in font, its frame question marks; with 3.13 a drawn frame, the
  text small; with 3.14 the graphical menu at 2880x1920, Windows started from it, a black box in its middle while
  Windows started; with 3.15 as QEMU draws it, Escape leading to the text menu; with 3.16 Fedora and Windows from
  the menu, every restart through the signed entry (`ACTIVE`).

## Kernel 7.3.5 revision 2: the TPM (2026-11-22)

- Installed: `7.3.5-300.sp11.2.fc45` (0115 and 0116, the TPM driver built in) with its signed image, under support
  3.16 with Secure Boot on.
- Confirmed: the standard checks but for the front camera's light and the crypto node; the bound devices revision
  1's plus `tpm_qcom_mssecapp`. The TPM: `/dev/tpm0` and `/dev/tpmrm0`, `has-tpm2` `yes`, PCR 0 as in Windows' logs
  (also after a sleep and a restart), the event log's replay to PCRs 0, 7 and 9, the four persistent keys Windows
  keeps; Windows afterwards with Windows Hello, the TPM ready, lockout counter 0 (`docs/hardware.md`, TPM). By hand
  (owner): the round's checks.
- Found: the kernel's start 3.0 s slower; one SELinux denial of `systemd-tpm2-setup`; the TPM refuses every command
  after `TPM2_Shutdown` until a restart.

## Kernel 7.3.5 revision 3 and support 3.17: the TPM's registration, the denial (2026-11-23)

- Installed: support 3.17 over 3.16, then `7.3.5-300.sp11.3.fc45` (0117) with its signed image, Secure Boot on.
- Confirmed: the standard checks but for the front camera's light and the crypto node; the TPM as with revision 2;
  init at 0.63 s (revision 2: 3.72 s), `tpm2.target` at 4.28 s; `systemd-tpm2-setup-early.service` skipped, no
  denial. By hand (owner): the round's checks.
- Found: the hardware still comes up about 3 s late (`docs/hardware.md`, TPM).

## The live media on 7.3.5 revision 3: no USB disk without the ADSP (2026-11-23)

- Media: the 45 1.4 image with 7.3.5 revision 3 and the ADSP blacklisted live: the live initramfs waited for its
  stick until the emergency shell.
- On the installed system: started with `module_blacklist=qcom_q6v5_pas`, the stick enumerated on neither port,
  either way round (`docs/hardware.md`, USB-C data). With the cover detached the KIP hub's HID devices stayed
  registered, and an initramfs built then carried `surface_aggregator_hub` (`docs/tablet-mode.md`).

## Fresh installation with an encrypted root, support 3.18 (2026-11-23)

- Media: the 45 1.4 image with 7.3.5 revision 3 and support 3.18, whose live initramfs starts the ADSP: the stick at
  5000 Mb/s, the live root mounted, no DSP crash (`docs/hardware.md`, The DSP on the live media).
- Installed: partitioned by hand beside Windows (Fedora's own 2 GB EFI partition, `/boot` ext4, `/` btrfs in LUKS2),
  then libdisplay-info, the pairings and the signed image.
- Confirmed: the passphrase typed on the Type Cover; `crypttab` and the boot entries, the signed ones too, carry the
  volume; the enrolled key outlived the reinstall (`ACTIVE`); `Enforcing` without a denial, the sensors online. By
  hand (owner): the live session's sound and battery level, the round's checks.

## The TPM opens the encrypted root, support 3.19 (2026-11-23)

- Installed: 3.19 over 3.18, Secure Boot on; a GRUB password; a key sealed against PCR 7 in key slot 1,
  `tpm2-device=auto` in `crypttab`, the initramfs rebuilt (`docs/hardware.md`, TPM).
- Confirmed: the next start opened the root without a prompt, 1.3 s after `systemd-cryptsetup` started; the SP11
  Windows entry `--unrestricted`, os-prober's Windows entry in `grub.cfg` without it. By hand (owner): GRUB's editor
  asked for the password, Windows started without it.

## One Windows entry, support 3.20 (2026-11-23)

- Installed: 3.20 over 3.19, Secure Boot on; os-prober 1.81-13.
- Confirmed: `GRUB_DISABLE_OS_PROBER=true`; the SP11 Windows entry alone in `grub.cfg` and the Secure Boot menu. By
  hand (owner): Windows once in Fedora's menu with Secure Boot off; with it on, Escape asked for the GRUB password,
  then showed the text menu.

## A poweroff after a sleep, support 3.21 and 3.22 (2026-11-23 and 24)

- Found: after a sleep 30 s into a start the TPM refused systemd-pcrextend's TPM2_Startup (0x101), and
  `FailureAction=reboot-force` turned the poweroff into a restart; with `shutdown`'s failure overridden, the `final`
  measurement did the same.
- Installed: 3.21 over 3.20, then 3.22; Secure Boot on.
- Confirmed: both drop-ins in effect; after a 31 s deep sleep the TPM answered as before it and the poweroff went
  through. By hand (owner): poweroffs stayed off.

## Kernel 7.3.5 revision 4: the LCD model's patches on the tested unit (2026-11-24)

- Installed: `7.3.5-300.sp11.4.fc45` (0118 to 0121) with its signed image, under support 3.22 with Secure Boot on.
- Confirmed: the standard checks but for the crypto node; the bound devices revision 3's (458), no new kind of
  kernel warning; the root opened by the TPM under the new image, 1.35 s after `systemd-cryptsetup` started; the
  three cpufreq policies and no line of 0120. By hand (owner): the round's checks.
- Seen: a start with the ADSP up early (4.84 s), the CDSP's IPCRTR open failing (`-121`) at 10.2 s and the touch
  controller at 12.8 s, as in such starts of revisions 2 and 3.

## A firmware update through Windows (2026-11-25)

- Changed: the Surface's firmware, through Windows, which had listed the update as installed since the end of
  October while the old version kept running (status 0xC0000058).
- Confirmed with 7.3.5 revision 4 and support 3.22: the signed entry (`ACTIVE`), the root opened by the TPM,
  `Enforcing`, no provider waiting for `sync_state`, the bound devices (458), the five sensors, a deep sleep; shim's
  loader stops as before (`docs/secure-boot.md`, shim's loader). By hand (owner): no passphrase prompt, mobile data,
  the lid woke the Surface.

## The GNSS feed in its own SELinux domain, support 3.23 (2026-11-27 and 28)

- Installed: a first build of 3.23 over 3.22, `dnf downgrade` to 3.22, a second build over it, and on 2026-11-28 a
  third (a comment corrected) by `dnf reinstall`; `Enforcing`.
- First build: `sendto` on systemd's notify socket (`kernel_t`) denied, so each start timed out; after the downgrade
  the feed's file read `unlabeled_t`.
- Second build: the feed relabelled (`sp11_gnss_exec_t`) and `active` in `sp11_gnss_t` with fixes for GNOME Maps
  near a window, no denial; paused across a deep sleep, stopped when Maps closed. Third build: the label and the
  socket unchanged, no denial.

## Pen daemon 3.1.0-5: the pen in libwacom (2026-11-28)

- Installed: `sp11-iptsd` 3.1.0-5 over 3.1.0-4 (the libwacom udev rule and tablet file).
- Confirmed: `libwacom-list-local-devices` names the stylus "Microsoft Surface Pro 11", bus `serial`, also after a
  wake, where 3.1.0-4 had "not supported by libwacom"; libinput's `Left-handed` `n/a`. By hand (owner): the tablet
  and the General Pen in GNOME's Graphics Tablets panel, the pen as before, after a wake too.

## Kernel 7.3.6 revision 1 from the Copr test channel, support 3.24 (2026-11-29)

- Installed: support 3.24 over 3.23, then `7.3.6-300.sp11.1.fc45` and its signed image `7.3.6-300.sp11.1.2` with
  dnf from the beta Copr project (its signing key imported once), Secure Boot on.
- Confirmed: the standard checks but for the crypto node; dnf listed the project's kernel packages and none of
  Fedora's; the bound devices revision 4's (458); the root opened by the TPM under the image signed on GitHub, 1.4 s
  after `systemd-cryptsetup` started; the POS tablet-mode switch alone, no `surface_hid` probe error; the battery's
  charge and state. By hand (owner): the round's checks, the keyboard folded back, charging, power modes and HDR.
- Found: one new kind of kernel error, the GPU's `Mx Level … not found in the RPMh list`, in a vote table that
  only A8xx GPUs receive (`docs/display.md`, Known issues).

## Support 3.25: the Windows entry's generator (2026-11-30)

- Installed: 3.25 over 3.24 with dnf; kernel 7.3.6 revision 1, Secure Boot on.
- Confirmed: the upgrade rebuilt `grub.cfg` and left no `grub.cfg.new`; the Windows entries of `grub.cfg` and the
  Secure Boot menu unchanged, on Windows' EFI partition, which the generator mounts as Fedora keeps it unmounted.
  By hand (owner): Windows started from the rebuilt menu, through shim and GRUB as in the boot before (Windows'
  measured-boot log).

## Kernel 7.3.6 revision 2 from the Copr test channel (2026-11-30)

- Installed: `7.3.6-300.sp11.2.fc45` and its signed image `7.3.6-300.sp11.2.2` with dnf from the beta Copr project
  under support 3.25, after 7.3.5 revision 3 and its image were removed; Secure Boot on. The same dnf run took 19
  Fedora updates (systemd 262.2 among them).
- Confirmed: the standard checks but for the crypto node, the CDSP again in Part D's boot after a restart; the
  device tree's model and the kernel's `Machine model:` line `Microsoft Surface Pro 11th Edition (OLED)`; the
  modem's PCIe link and mobile data, also after a suspend; the root opened by the TPM; no SELinux denial. Fedora's
  `qcom-firmware-extract` 21 ran through on the device (`docs/hardware.md`, Firmware), and the next boot came up
  as before. By hand (owner): the round's checks.
- Found: dnf listed no revision 2 until `--refresh` (`docs/pipeline.md`, Kernel channels). The bound devices
  revision 1's plus PCIe's bandwidth controller on the modem's root port (`0005:00:00.0`), which no diagnostics
  since 7.3.3 revision 5 show; not traced.

## Support 4.0: the DSP firmware from Fedora's `qcom-firmware-extract` (2026-11-30)

- Installed: 4.0's files, then still numbered 3.26, over 3.25 with dnf under kernel 7.3.6 revision 2, Secure Boot
  on, with Fedora's `qcom-firmware-extract` 21 and the package it built in revision 2's round; then the second
  build, whose unit waits at a shutdown for the tool, with `dnf reinstall`. 4.0 carries the second build's files.
- Confirmed: 3.25's Denali directory removed; every initramfs with the tool's ADSP image and the `adsp_dtb.mbn.xz`
  link; the DSPs started from the tool's files, no firmware load failure; both DSPs over FastRPC, the battery, the
  speaker stage with VI+CPS feedback, the five sensors' readings as in revision 2's round; the root opened by the
  TPM. With the tool's package removed the unit ran the tool at the next start, in about 2 minutes; a restart 53 s
  into that run waited 70 s for it, and `sp11-secureboot.service`'s copy followed (`docs/hardware.md`, Firmware).
  By hand (owner): the GPU in Settings.
- Found: under the first build a restart ended the tool 7 s into the last of three images; the images of the
  earlier rebuild still held the firmware, and nothing was left in `/boot` or `/var/tmp`. Once the login's TPM
  measurement failed without a sleep before it (`docs/hardware.md`, TPM). The Surface hub's `received response
  before ACK` once, in no earlier round; not traced.

## The live ISO with support 4.0 (2026-11-30)

- Started: the ISO with kernel 7.3.6 revision 2, support 4.0 and the firmware package step 32 built, from a stick
  with Secure Boot off; nothing installed.
- Confirmed: the live start from the package's compressed firmware, no firmware load failure, both DSPs running,
  the firmware unit skipped, the speaker protection at both playbacks, the battery reading. Afterwards Secure Boot
  on again and the installed system through the signed entry (ACTIVE).
- Found: the ADSP came up 10.9 s after its image, after two notifications to the CDSP timed out (`docs/hardware.md`,
  Firmware); the stick enumerated at 13.1 s, 6.9 s on 2026-11-23.

## Support 4.1: the Bluetooth address from the firmware (2026-11-30)

- Installed: 4.1 over 3.26 (4.0's files) with dnf under kernel 7.3.6 revision 2, Secure Boot on; the upgrade erased
  `/etc/sp11/bluetooth-address`.
- Confirmed: at the start `sp11-bluetooth-address@hci0.service` set the address it derived from
  `MacAddressEmulationAddress` (`status 0x00`), and the controller kept the address it had with the file; the
  keyboard's and the pen's bonds still listed, the keyboard connected. After a deep sleep the same address and the
  keyboard connected again, with no second run of the service. SELinux `Enforcing`, no denial in the boot
  (`docs/hardware.md`, Bluetooth address).

## Support 4.2: the Wi-Fi address from the firmware (2026-12-01)

- Installed: 4.2 over 4.1 with dnf under kernel 7.3.6 revision 2, Secure Boot on.
- Confirmed: udev reported no failure of the Wi-Fi address rule's helper at the start; at a deep sleep
  NetworkManager put back Windows' Wi-Fi address as the interface's own, and the permanent address stayed the chip's
  placeholder. The connection kept the per-network address it had with 4.1, after the start and after the wake.
  SELinux `Enforcing`, no denial in the boot (`docs/hardware.md`, Wi-Fi address).

## Support 4.3: Fedora's audio topology and the speakers' correction filter (2026-12-01)

- Installed: 4.3 over 4.2 with dnf under kernel 7.3.6 revision 2, Secure Boot on, with `qcom-firmware` 20261124;
  then the second build, which adds the correction filter's rule, with `dnf reinstall`. 4.3 carries the second
  build's files.
- Confirmed: at the first start no plain topology file, Fedora's graph loaded, the package's profile selected and
  the amplifier gain at 6 before the first sound, where it was 24 with 4.2. Eight playbacks over the two builds,
  three of them after a deep sleep: both amplifiers' stream setup each time, no fault and no SoundWire error line,
  both amplifiers attached. The microphones through the VA path: speech at -26 dBFS rms, no clipping. With the
  second build the speakers' sink carried the filter from its creation, without an error line of PipeWire or
  WirePlumber. SELinux `Enforcing`, no denial in either boot (`docs/hardware.md`, Audio). By hand (owner): the
  speakers sound better with the filter than without it.
- Found: loading the filter into the running sink, as the round's tool did for a comparison by ear, makes
  PipeWire's ALSA plugin log `can't copy value for 'audioconvert.filter-graph.0'`; the package never does that.

## Support 4.4: the package's own Bluetooth address helper (2026-12-01)

- Installed: 4.4 over 4.3 with dnf under kernel 7.3.6 revision 2, Secure Boot on; only the helper differs.
- Confirmed: at the start the helper waited for the kernel's notice of the controller's setup and sent the address
  once (`hci0: public address set (its setup ended 1.2 s after this started)`), and the service finished within 2 s
  of its start. The controller kept the address it had with 4.3; the keyboard's and the pen's bonds still listed,
  the keyboard connected. After a deep sleep the same address, with no second run of the service. SELinux
  `Enforcing`, no denial in the boot (`docs/hardware.md`, Bluetooth address). By hand (owner): the detached
  keyboard typed before and after the sleep.

## Support 4.5: one support RPM for every SKU (2026-12-01)

- Installed: `sp11-surface-support` 4.5 over 4.4 together with `sp11-surface-modem` 4.5, in one dnf call, under
  kernel 7.3.6 revision 2 with Secure Boot on. The installed files are 4.4's but for `sp11-grub-defaults`,
  `sp11.env`, `sp11-diag` and the new `sp11-modem.env`.
- Confirmed: both packages verify with `rpm -V`, the GNSS feed and `sp11-modem.env` belong to
  `sp11-surface-modem`, and the three kernels' boot entries kept the 5G tree. With the modem package removed
  `GRUB_DEVICETREE` named the OLED tree and the feed's policy module was unloaded; the support package,
  reinstalled then, printed its hint for the model with 5G. With the modem package installed again the setting
  and the entries were the earlier ones and the feed carried its label, `sp11_gnss_exec_t`.
- After a restart: the modem listed, mobile data connected, and connected again after a deep sleep; the feed's
  socket listening, ModemManager started with its quick suspend and resume, no 45 s wait in the shutdown before;
  SELinux `Enforcing`, no denial in the boot (`docs/modem.md`, The package).
- Not checked: the boot entries while the package was removed (the step that reads them was not run), and a
  start from a boot entry: with Secure Boot on the unit starts from its signed boot image.

## Support 4.6: the support RPM built from sources (2026-12-01)

- Installed: `sp11-surface-support` and `sp11-surface-modem` 4.6 over 4.5 in one dnf call, under kernel 7.3.6
  revision 2 with Secure Boot on. No installed file differs from 4.5's: the packages come from a source RPM
  rebuilt in a Fedora 45 buildroot (`docs/pipeline.md`, Versions and content pins).
- Confirmed: both packages verify with `rpm -V`; the three kernels' boot entries and the GRUB font under `/boot`
  unchanged. After a restart Wi-Fi and mobile data connected, the modem listed, both DSPs running; SELinux
  `Enforcing`, no denial in the boot; the kernel's error lines are among those of the 4.5 round.
- New among the start's error lines, twice at the login screen: `polkitd`'s `Error evaluating admin rules`, its
  helper `pkla-check-authorization` (Fedora's `polkit-pkla-compat`) reporting `Invalid user` for 60578, the first
  of systemd's UIDs for dynamic greeter users. No package version differs from the 4.5 round's but the two
  support packages; not traced.

## Support 4.7: the Wi-Fi board file written on the device (2026-12-01)

- Installed: `sp11-surface-support` and `sp11-surface-modem` 4.7 over 4.6 in one dnf call, under kernel 7.3.6
  revision 2 with Secure Boot on; `atheros-firmware` 20261124-1.
- Confirmed: after the upgrade `board.bin` had the checksum of 4.6's file and the time of the upgrade, so the
  package's trigger had written it; its label's type is `lib_t`, it is listed as the support package's, and
  `rpm -V` is silent. A reinstall of `atheros-firmware` with dnf wrote the file again, with the same checksum.
  After a restart Wi-Fi connected; SELinux `Enforcing`, no denial in the boot; both DSPs running
  (`docs/hardware.md`, Wi-Fi).
- The start's error lines are those of the 4.6 round without its two polkit lines, and with the `qcom-battmgr`
  devices' `failed to send synthetic uevent: -11` lines, which the second 4.3 round's start also had.

## Support 4.7 from the Copr channel (2026-12-01)

- Installed: nothing new. The branch's push had Copr build support 4.7 in the beta project (build 11418604), and
  the device reinstalled `sp11-surface-support` and `sp11-surface-modem` from that repository with
  `dnf --refresh reinstall`, in place of the same version installed from files.
- Confirmed: dnf listed both packages and the source package from the Copr repository and replaced both without
  a question about a key; the packages then carried the repository's signature, where the ones from files had
  none; `rpm -V` silent, the Wi-Fi board file's checksum unchanged, Wi-Fi and mobile data connected, without a
  restart (`docs/pipeline.md`, Support channel).

## Support 4.8: dead code and stale comments removed (2026-12-02)

- Installed: `sp11-surface-support` and `sp11-surface-modem` 4.8 over 4.7 with `dnf --refresh upgrade` from the
  beta project (Copr build 11419995), under kernel 7.3.6 revision 2 with Secure Boot on; then the modem package
  once more with `dnf reinstall`, so that 4.8's own scripts ran.
- Confirmed: both packages with the repository's signature, `rpm -V` silent, the Wi-Fi board file's checksum
  unchanged, the audio selector the package's. `sp11-secureboot status` gave the same key, menu, kernel and
  result lines before the upgrade, after it and after a restart, which came through a signed entry (three
  kernels ready); one Windows entry in the regenerated menu.
- The feed's file read `sp11_gnss_exec_t` after the upgrade and after the reinstall, its socket active. After
  the restart the address unit set the controller's address 1.0 s into its run and the address was the one
  before; the keyboard connected with its bond; Wi-Fi and mobile data connected; SELinux `Enforcing`, no denial.
- The location: with GNOME Maps open the feed passed 787 fixes in a session of 13 min 28 s. In the start before,
  it paused for a sleep, resumed and stopped; its two sessions there, within five and a half minutes of that
  start, had counted none (`docs/gnss.md`).
- The diagnostics against 4.7's: the two packages differ and nothing else; 458 bound devices, 222 modules, both
  DSPs running. Lines of that start the notes know: the CDSP's QRTR open timing out (`docs/kernel.md`), and the
  login's TPM measurement failing in a start without a sleep (`docs/hardware.md`, TPM).

## Support 4.9: the tools simplified (2026-12-02)

- Installed: `sp11-surface-support` and `sp11-surface-modem` 4.9 over 4.8 with `dnf --refresh upgrade` from the
  beta project (Copr build 11420213), under kernel 7.3.6 revision 2 with Secure Boot on.
- Confirmed: both packages with the repository's signature, `rpm -V` silent, the audio selector the package's.
  The upgrade wrote GRUB's menu with the changed generator and ran the changed Secure Boot tool: `grub.cfg`, the
  tool's entries file and menu file and the 21 files of the drawn menu kept their checksums; one Windows entry.
- `sp11-secureboot status` gave the same key, menu, kernel and result lines before the upgrade, after it and one
  minute into the next start, which came through a signed entry (three kernels ready). `sync` by hand found the
  ESP: `entries: /boot/grub2/sp11-secureboot.cfg unchanged` and `SYNC OK: 3 kernel(s) ready for Secure Boot`.
- The diagnostics against 4.8's: the two packages differ and nothing else; 458 bound devices, 222 modules, both
  DSPs running; no SELinux denial in that start.
- After the restart (owner): GRUB's menu looked as before; Wi-Fi and mobile data connected.

## sp11-sensors 1.16 and the packages from Copr (2026-12-02)

- Installed: `sp11-sensors` 1.16 over 1.15 from its file with `dnf install`, under kernel 7.3.6 revision 2 and
  support 4.9; the packages channel's beta project enabled with `dnf copr enable`; `libssc` and `libdisplay-info`
  reinstalled from it (Copr builds 11421875 and 11421878), which imported the project's key `4b98b42e6d6ab996`.
- Confirmed: the installed 1.15 had the host's files (`rpm -Vp --nomtime` silent). With 1.16 dnf's main
  configuration excludes nothing, `updates` the kernel packages and `iio-sensor-proxy`, the beta project nothing.
  `dnf list` over all the device's repositories, third-party ones included, showed `iio-sensor-proxy` installed and
  from the beta project only, and `libdisplay-info` from Fedora at `0.3.0-2.fc45` beside the beta project's
  `0.3.0-2.sp11.1`.
- The beta project's four packages (hexagonrpc, libssc, iio-sensor-proxy, libdisplay-info), downloaded with
  `dnf download`, against the installed ones with `rpm -Vp --nomtime`: silent for all four. The two reinstalled
  packages carry the project's signature; `iio-sensor-proxy` and `hexagonrpcd-adsp-sensorspd` stayed active
  without a restart.

## The image's test repository (2026-12-02)

- Enabled: the image's beta project (`docs/pipeline.md`, Kernel channels) with `dnf copr enable`, under kernel
  7.3.6 revision 2 with both 7.3.6 images installed from the kernel's beta project; nothing installed.
- Confirmed: `dnf list` showed both images installed and the project offering the same two versions.
- Found: `dnf upgrade sp11-kernel-secureboot` offered to reinstall revision 1's image, a rebuild with the installed
  build's files (declined).

## The live ISO with support 4.9 and sp11-sensors 1.16 (2026-12-02)

- Started: the ISO from main `707ccce` with kernel 7.3.6 revision 2, support 4.9 with `sp11-surface-modem`,
  `sp11-sensors` 1.16 and Copr's libssc, hexagonrpc and iio-sensor-proxy, from a stick with Secure Boot off;
  nothing installed.
- Confirmed: no firmware load failure, both DSPs running, the Bluetooth address set by the package's helper, no
  failure of the Wi-Fi address helper, no failed unit. Wi-Fi and mobile data connected; both amplifiers' stream
  lines at playback. The sensors stack: both services active, the five sensors' readings, and by hand (owner)
  `monitor-sensor`'s tilt and compass heading, auto-rotation and automatic brightness. The amplifier gain and both
  speakers by hand (owner). Afterwards Secure Boot on again and the installed system through the signed entry
  (ACTIVE).
- Lines without effect: the CDSP's assert once between two sensor readings, recovered in 0.3 s (`docs/sensors.md`,
  Known issues); the audio profile's boot sequence (`docs/hardware.md`, Audio); two SELinux denials in Fedora's
  own domains (`alsa_t` at `alsa-state`'s start, `xdm_t` at the login); and systemd's "changed on disk" note in
  the status of the sensors' units: Fedora's `livesys` disables services at run time, which marks every unit file
  outdated (systemd 262, `manager_unit_files_changed()`).

## Support 4.10: the LCD model's package (2026-12-02)

- Installed: `sp11-surface-support` and `sp11-surface-modem` 4.10 over 4.9 with `dnf --refresh upgrade` from the
  beta project (Copr build 11423675), under kernel 7.3.6 revision 2 with Secure Boot on. The project offered
  `sp11-surface-lcd` 4.10 next to them.
- Confirmed: both packages with the repository's signature, `rpm -V` silent. The upgrade ran the changed
  `sp11-grub-defaults`: `grub.cfg`, the Secure Boot tool's entries file and menu file kept their checksums, and
  `GRUB_DEVICETREE` and the three boot entries kept the 5G tree (`docs/lcd.md`).
- `dnf install sp11-surface-lcd` failed to resolve: the installed modem package conflicts with it.
- `sp11-secureboot status` gave the same key, menu, kernel and result lines before the upgrade, after it and after
  the next start, which came through a signed entry (three kernels ready).
- The diagnostics against 4.9's: 458 bound devices, 222 modules, both DSPs running, the journal's error lines of
  the kinds 4.9's start had, the digitizer's section once; no SELinux denial in that start. Wi-Fi and mobile data
  connected.

## Support 4.11: the DSP firmware without Fedora's tool (2026-12-03)

- Installed: `sp11-surface-support` and `sp11-surface-modem` 4.11 over 4.10 with `dnf --refresh upgrade` from the
  beta project (Copr build 11425986), with `msitools`, `libmsi1` and `libgcab1`, under kernel 7.3.6 revision 2 with
  Secure Boot on. `dnf remove qcom-firmware-extract` then removed Fedora's tool and the 57 packages only it needed
  (44 MiB); the tool's firmware package stayed.
- Confirmed: both packages with the repository's signature, `rpm -V` silent. With `qcadsp8380.mbn.xz` moved aside
  the unit's helper copied the six files from Windows; with the Windows partition made inaccessible to it, it
  downloaded Microsoft's package; with the marker of a cut-short installation it rebuilt every initramfs, and a stop
  waited for that (`docs/hardware.md`, Firmware). After the copy and after each download the six files had the
  checksums of those Fedora's tool had installed, and every initramfs held the ADSP's firmware and the cryptsetup
  generator.
- The first copy from Windows downloaded instead: GNOME Files had the partition mounted, and ntfs-3g refused the
  helper's second mount. With the partition unmounted the helper copied from it.
- The next start booted both DSPs from the helper's files and skipped the unit; `sp11-secureboot status` gave the
  lines of before the upgrade. No SELinux denial in the boots of the helper's runs or in that start.
- The diagnostics against 4.9's: its 458 bound devices and five of an Apple device on USB-C, both DSPs running, the
  same audio nodes, sensor readings and video codec, no new kind of error line but one of that device.

## The TPM key bound to PCRs 7, 9 and 15 (2026-12-05)

- Changed, under kernel 7.3.6 revision 2 with support 4.12, systemd 262.2 and Secure Boot on:
  `GRUB_DISABLE_LINUX_UUID=true`, after which `grub2-mkconfig` wrote `root=/dev/mapper/luks-<uuid>` into the three
  boot entries and `/etc/kernel/cmdline`; `tpm2-measure-pcr=yes` in `crypttab`; a dracut file in
  `/etc/dracut.conf.d/` for systemd-pcrextend's socket, the initramfs rebuilt and synced; the PCR 7 key in key slot
  1 replaced by a key bound to PCRs 7, 9 and 15 in key slot 2 (`docs/secure-boot.md`, What it protects).
- Confirmed: the new initramfs held the socket, its service and its link. Still with the PCR 7 key, the start
  through the signed entry measured the root's key into PCR 15 as the unlock finished, 1.7 s after it began. Two
  starts with the new key opened the root without a prompt, in 1.5 and 1.6 s; a start with an argument added in
  GRUB's editor got the passphrase prompt, and the passphrase's unlock was measured too.
- Root's account locked; the EFI partition on `nvme0n1`, the disk support 4.13's firmware helper reads. No SELinux
  denial and no TPM error in the diagnostics' start. The way back was not run: the unit keeps the new key.

## Support 4.13: the firmware from the boot disk, the measurement socket from the package (2026-12-05)

- Installed: `sp11-surface-support` and `sp11-surface-modem` 4.13 over 4.12 with `dnf --refresh upgrade` from the
  beta project (Copr build 11440794), under kernel 7.3.6 revision 2 with Secure Boot on; the TPM round's dracut
  file removed from `/etc/dracut.conf.d/`.
- Confirmed: both packages with the repository's signature, `rpm -V` silent; the upgrade's `grub2-mkconfig` left
  `root=/dev/mapper/luks-<uuid>` in the three boot entries. With `qcadsp8380.mbn.xz` moved aside and Windows
  unmounted, the helper copied the six files from the Windows partition of the disk that holds `/boot/efi`, with
  the checksums of before, and rebuilt every initramfs; each held the ADSP's firmware, the cryptsetup generator and
  the socket's three files, from the package's dracut file alone.
- The next start got `TPM policy does not match current system state` and the passphrase prompt, PCR 9 having
  changed, and the passphrase's unlock was measured into PCR 15; both DSPs booted from the helper's files.
  `systemd-cryptenroll` in that start enrolled the key in key slot 1 and wiped slot 2, and the start after opened
  the root without a prompt, in 1.5 s (`docs/secure-boot.md`, What it protects).
- `sp11-secureboot status` gave the lines of before the upgrade; no SELinux denial in the helper's boot or the last
  start. The diagnostics against the TPM round's: the same 458 bound devices and 222 modules, both DSPs running, the
  same kinds of error line but two. The Bluetooth controller's first power-on failed
  (`Reading QCA version information failed (-110)`), a first in the rounds' output, and the driver's retry brought
  it up; `surface_serial_hub` skipped an invalid frame, as in four earlier rounds.

## hexagonrpc 0.5.0-10: the `..` guard and the ADSP-only udev rule (2026-12-07)

- Installed: `hexagonrpc` 0.5.0-10 over 0.5.0-9 with `dnf --refresh upgrade` from the packages' beta project (Copr
  build 11445773), under kernel 7.3.6 revision 2 with support 4.13 and Secure Boot on; then a restart.
- Confirmed: the installed 0.5.0-9 had the files of the way back's package (`rpm -Vp --nomtime` silent); 0.5.0-10
  with the project's signature, `rpm -V` silent. Before the restart the three FastRPC nodes were `root:fastrpc`
  `0660`; after it `fastrpc-adsp` still was, and `fastrpc-cdsp` and `fastrpc-cdsp-secure` were `root:root` `0600`,
  also once the CDSP's recovery had made them again.
- The TPM key opened the root; `hexagonrpcd-adsp-sensorspd` and `iio-sensor-proxy` active, the five sensors read
  (`light=5 magnetometer=49 compass=27 accelerometer=125 gyroscope=125`) and the proxy had orientation, light and
  compass. The daemon's log held no request with `..`; it had as many lines as 0.5.0-9's in the TPM round's
  diagnostics (2,392), with the same requests where the diagnostics show them. No SELinux denial.
- The CDSP asserted once (`sleep_statsi.c:537`) during the sensors check (`docs/sensors.md`, Known issues). The way
  back was not run.

## Kernel 7.3.8 revision 1 from the Copr test channel (2026-12-07)

- Installed: `7.3.8-300.sp11.1.fc45` and its signed image `7.3.8-300.sp11.1.2` with `dnf --refresh install` by
  name from the beta Copr projects, under support 4.13 and hexagonrpc 0.5.0-10 with Secure Boot on. The same
  transaction removed 7.3.5 revision 4 and its image, by dnf's limit of three kernels (`docs/secure-boot.md`, The
  signed image and its package); dnf imported the image project's key, the one `COPR_KEYS` pins.
- Confirmed: the standard checks but for the boot entry's lines and the crypto node; the saved default and the
  image's name `k26dd07e`, computed beforehand. The first start got the passphrase prompt (`TPM policy does not
  match current system state`); the key enrolled again in it (key slot 2, slot 1 wiped) opened the next start
  without a prompt, in 1.5 s. By hand (owner): the round's checks.
- Patch 0119: both amplifiers' `PA Volume` at `max=6`, set to 6 (-9 to 0 dB); 0120: no `SP11 ` control left. The
  speakers' stream was `S16_LE`, 2 channels, 48 kHz; both amplifiers' stream lines at every playback, also after
  the suspend, and no fault line. Wi-Fi and mobile data also after the suspend; no SELinux denial.
- The diagnostics against 7.3.6 revision 2's of the same day: the same 222 modules; 458 bound devices against 459,
  PCIe's bandwidth controller on the modem's root port missing as under 7.3.6 revision 1 (not traced); no new kind
  of error line. The CDSP asserted once (`sleep_statsi.c:537`) during the sensors check (`docs/sensors.md`, Known
  issues). The way back was not run.

## Support 4.14: the TPM key enrolled again after a kernel's install (2026-12-09)

- Installed: `sp11-surface-support` and `sp11-surface-modem` 4.14 from the beta project, under kernel 7.3.8
  revision 1 with Secure Boot on: over 4.13 with `dnf --refresh upgrade`, then Copr's two later builds of the
  version with `dnf --refresh reinstall`, the last build 11462334.
- Confirmed: both packages with the repository's signature, `rpm -V` silent. The start had the stub's boot
  secret, and `sp11-secureboot pcr9` printed the TPM's PCR 9 for the running kernel's entry; the start's event log
  held the two PCR 9 events (`docs/hardware.md`, Measured boot and the disk).
- `kernel-install add` for the running kernel wrote the entry's value into the mark. With the initramfs then
  rebuilt by `dracut -f --no-reproducible` and synced, the next start got the passphrase prompt and the unit ended
  as failed, its one line naming both values. PCR 9 was the value the tool had printed before the restart; the
  key, in slot 1, and the mark stayed.
- After a second `kernel-install add` the next start got the prompt again, and the unit enrolled the key 2.8 s
  after the unlock was measured into PCR 15, in 2.7 s: key slot 2, slot 1 wiped, the mark removed, the token bound
  to PCRs 7, 9 and 15. The start after opened the root without a prompt, in 1.6 s, and systemd skipped the unit.
- `sp11-secureboot status` gave the lines of before; no SELinux denial in the three starts. The diagnostics
  against 7.3.8 revision 1's: the same 458 bound devices and 222 modules; of the error lines only the battery
  devices' `failed to send synthetic uevent: -11` at the start, which support 4.13's round had, are not in that
  round's. The CDSP asserted once (`sleep_statsi.c:537`) during the sensors check (`docs/sensors.md`, Known
  issues). The way back was not run.
