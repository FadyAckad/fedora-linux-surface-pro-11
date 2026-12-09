# Hardware
The tested unit and how the build identifies it, its firmware, audio, Wi-Fi, Bluetooth, pen, power supplies, video
codec and USB-C, the DSP on the live media, the Windows GRUB entry, and the Bluetooth pairings shared with
Windows. Sleep and its wake sources: `docs/sleep.md`. The 5G modem: `docs/modem.md`. The cameras: `docs/camera.md`.

## Tested unit

- Product `Microsoft Surface Pro with 5G, 11th Edition`, SKU `Surface_Pro_with_5G_11th_Edition_2077`, X1E80100,
  Samsung (SDC) OLED 2880x1920. The Bluetooth and Wi-Fi addresses are per unit: the support RPM derives both on the
  device (Bluetooth address, Wi-Fi address), and step 05 writes the Bluetooth address to `build/hardware.env` for
  step 70's pairing export.
- Device tree: `qcom/x1e80100-microsoft-denali-oled.dtb`; the 5G SKU boots
  `qcom/x1e80100-microsoft-denali-oled-5g.dtb`, the same tree plus its modem. On an installed system the package
  `sp11-surface-modem` selects it (`docs/modem.md`, The package). In the pipeline `dtb_for_hardware` in
  `scripts/lib.sh` picks the tree by chip and panel maker, then by SKU (`SP11_SKU_5G_REGEX`), for the ISO's menu,
  the signed boot image and the packages the ISO gets; the OLED SKUs without a modem keep the OLED tree. The LCD
  model, an X1P64100 with an `LGD` panel under the non-5G SKU's strings, takes `qcom/x1p64100-microsoft-denali.dtb`
  and `sp11-surface-lcd` (`docs/lcd.md`).
- Upstream regexes match only the non-5G SKU (`Microsoft Surface Pro, 11th Edition`, `_2076`) and need
  `( with 5G)?` / `(_with_5G)?`; step 05 self-tests every regex, and which unit takes which tree, against both OLED
  SKUs and the LCD model.
- DTB loader: stubble's `x1e80100-microsoft-denali.json` (Fedora's `kernel-uki-dtbloader` hardware-ID table) matches
  this SKU only by its EDID-based `ext1` ID, `ca2ff828-b404-5253-9e0e-579c93bfb059` in `systemd-analyze chid`, which
  the SP11 build's `.hwids` section maps to `microsoft,denali-oled`. Whether the stub gets the panel's EDID at boot
  is not verified, so the DTB is loaded explicitly (`GRUB_DEVICETREE`).
- Windows identity queries (step 05): the built-in panel is the `WmiMonitorID` instance whose
  `WmiMonitorConnectionParams.VideoOutputTechnology` is 2147483648; the controller address is
  `DEVPKEY_Bluetooth_RadioAddress` of the Bluetooth-class device `QCA_SHB\UART_H4_HMT\...`, formatted `{0:X12}`;
  radios under `USB\` are skipped.

## Firmware

- The ADSP, CDSP and GPU blobs are Windows' (DriverStore packages `surfacepro_ext_adsp8380*`,
  `qcnspmcdm_ext_cdsp8380*`, `qcdx8380*`); Fedora's `qcom-firmware` has no Denali directory. The Denali tree
  requests `qcadsp8380.mbn`, `adsp_dtb.mbn`, `qccdsp8380.mbn`, `cdsp_dtb.mbn`, the zap shader `qcdxkmsuc8380.mbn`
  and the video codec's `qcvss8380.mbn` (in `qcdx8380*`), and nothing else: the same six in all five Denali trees of
  7.3.6 revision 2 (2026-12-03). Step 36 fails when a new kernel's tree asks for a name no support package carries
  (`docs/pipeline.md`, Step 36).
- From support 4.11 the support RPM's `sp11-firmware-extract` copies them on the device, run by
  `sp11-firmware-extract.service` at a start while `qcadsp8380.mbn.xz` is missing. It mounts each NTFS partition
  of the disk that holds `/boot/efi` read-only with ntfs-3g and takes the newest copy of each file under
  `Windows/System32/DriverStore/FileRepository`.
  It writes them into `/usr/lib/firmware/updates/qcom/x1e80100/microsoft/Denali/`, xz-compressed under Windows'
  names and `qcadsp8380.mbn.xz` last, then rebuilds every kernel's initramfs. The kernel's firmware loader reads xz
  with no integrity check or CRC32 only (`FW_LOADER_COMPRESS_XZ`), hence `xz -C crc32`. The support RPM owns the six
  files as `%ghost`.
- The unit is `Type=exec`: the start does not wait for the helper, which may wait hours for a network.
- Up to 3.25 the support RPM carried the six files itself, uncompressed in the plain directory under the names the
  tree requests (`adsp_dtb.mbn` and `cdsp_dtb.mbn` are Windows' `*_dtbs.elf`), and an upgrade to 4.0 to 4.10 deleted
  them. In an upgrade from 3.x, 4.11's `%pre` packs them into `updates/` under Windows' names before rpm removes
  them, and the unit does not run. From 3.22 and from 3.12 all six arrived unchanged and owned by 4.11, in an
  upgrade of 10 to 13 s with its scriptlets (host, the real packages, 2026-12-03).
- From 4.0 to 4.10 the unit ran Fedora's `qcom-firmware-extract` (21), which installs a package it builds,
  `qcom-x1e-firmware-extracted-x1e80100-microsoft-denali` (12 files in the same directory). Step 32 still builds
  that package for the ISO: a system from the ISO has the files, and the unit does not run there. With both packages
  installed both own the files, and the files stay when either package goes. Where the support RPM alone owns them,
  its removal or a downgrade below 4.11 deletes them (host, 2026-12-03).
- Where no NTFS partition has all the files (no Windows; a BitLocker volume, which blkid reports as `BitLocker`, is
  not read), the helper waits for a network connection as long as the system runs. It reads the newest
  `SurfacePro11_*.msi` link from Microsoft's Download Center page for the Surface Pro 11 (106119; `FIRMWARE_PAGE` in
  `sp11.conf`, in `sp11.env`), downloads the package (617 MB) and unpacks it with `msiextract` (1.6 GB). A failed
  run is retried at the next start.
- Up to 4.12 the helper mounted the NTFS partitions of every disk as root, a USB stick's included; from 4.13 only
  those of the disk that holds `/boot/efi`, so Windows on another disk counts as none. On the host (2026-12-05),
  with an NTFS stick in Windows' layout attached before the boot disk, 4.12 installed the stick's files and 4.13
  those of the boot disk's Windows; with no Windows on the boot disk 4.13 mounted nothing and went to the download.
  On the device 4.13 copied the six files from the Windows partition of the boot disk (2026-12-05).
- The page answers plain curl, and the helper's link extraction named the then-current file on all 26 archived
  copies of the page since 2024-09 and on the live page (2026-12-02 and 03). The download is checked by TLS only:
  the helper takes whichever file is current, so no checksum is pinned (the release history: `docs/pipeline.md`,
  `FIRMWARE_MSI`).
- The package's files equal this unit's DriverStore copies byte for byte (2026-12-02). Its licence terms
  (`surfaceinstalleula.rtf`) allow one copy on your device and forbid publishing it for others to copy: the device
  and the builder's host download it, no package carries it.
- The support RPM requires ntfs-3g, curl, msitools and xz. Fedora 45 Workstation lacks only msitools with libmsi1
  and libgcab1 (0.6 MB, 2.7 MB installed). Fedora's tool took 58 packages and 44 MiB on the device (rpm-build,
  dislocker, Ruby; 2026-11-30).
- On the LCD model the helper takes the four DSP files only: the package's 8380 zap shader and video image differ
  from the `qcom-firmware` copies `sp11-surface-lcd` links, which they would override from `updates/`
  (`docs/lcd.md`).
- On the host (2026-12-03) the helper ran unmodified as root in a private mount namespace, with NTFS images on loop
  devices and stand-ins for dracut and the package's download (the page fetched live). It passed over a partition
  without Windows and an older copy of a file, took the package where Windows lacked the GPU's files, and wrote
  files equal to the tool's package byte for byte (six; four on the LCD model). It took 5 s from Windows and 11 to
  13 s from the package, dracut aside.
- On the tested unit with 4.11 (2026-12-03) the helper copied the six files from Windows and, with the partition
  made inaccessible to it, downloaded the package (1 min 49 s with the three images); both times the files equalled
  those of Fedora's tool's package. With the marker in place a start rebuilt every image and a stop waited for it;
  the next start booted both DSPs from the helper's files, the unit skipped (`docs/verified.md`).
- A Windows partition mounted when the helper starts is not read: ntfs-3g refuses a second mount
  (`Mount is denied because the NTFS volume is already exclusively opened.` under GNOME Files' mount, 2026-12-03),
  and the helper downloads the package instead. At a start that happens with a line for Windows in `/etc/fstab`
  (the unit starts after `local-fs.target`); Files mounts only after the login.
- A run of Fedora's tool on the tested unit took about 2 minutes: the mount and the copy from Windows 8.5 s, about
  30 s per initramfs image (2026-11-30). Under the unit dracut's output fills the journal: Fedora's dracut
  configuration logs at level 5 there.
- A shutdown stops the unit before `sp11-secureboot.service` copies the initramfs onto the ESP (3 ms apart,
  2026-11-30). Its stop waits, at most 10 minutes, while the helper installs the files and rebuilds the images; the
  search, the wait for the network and the download end at once.
- The helper writes and syncs a marker, `/var/lib/sp11-firmware/installing` (the unit's `StateDirectory=`), before
  the first file and removes it once every image is rebuilt and synced. The unit also runs at a start that finds the
  marker, which a run cut short there anyway (power lost) or a failed rebuild leaves: with every file passing
  `xz -t` the helper redoes the rebuild alone, else it removes `qcadsp8380.mbn.xz` and the marker and begins again.
  A rebuild that keeps failing is retried at every start.
- In the host setup above (2026-12-03): with the marker and intact files the helper ran dracut alone; with the
  marker and `adsp_dtbs.elf.xz` cut to half it redid the whole run from Windows; with `qcadsp8380.mbn.xz` cut to
  half and no network it removed that file and the marker before the wait. A failing dracut left the six files and
  the marker. With `nm-online` failing twice the helper waited on, then downloaded the package.
- Under the host's systemd, with the unit's lines and a stand-in helper (2026-12-03): a stop 3 s into a 12 s
  installation or rebuild took 9.1 to 10.2 s, one in the search, the network wait or the download 45 to 101 ms. A
  failed rebuild failed the unit at once and kept the marker. The unit ran in three of the four states of
  `qcadsp8380.mbn.xz` and the marker, not with the file present and no marker. With support 4.0 a restart 53 s into
  the tool's run waited 70 s; without the wait the stop ended the tool 7 s into the last of three images
  (2026-11-30).
- The unit has its own `/tmp`, `/var/tmp` and mount namespace (`PrivateTmp=yes`), which systemd removes at its stop
  with whatever a run cut short left there. Without it, one of 17 stops under the host's systemd left the helper's
  temporary folder, its exit trap cut short (not traced); with it none of 7 runs left anything, and the Windows
  partition's mount was not visible outside the unit (2026-12-03).
- The kernel unpacks the ADSP's image (22 MB from 8 MB of xz) before it boots it, so the ADSP starts about 0.74 s
  after the CDSP, whose image is small; with the plain files both started within 16 ms (2026-11-23 and 30). In the
  live start of 2026-11-30 the CDSP, up by then, did not answer the two notifications of the ADSP's start
  (`timeout waiting for subsystem event response`, 5 s each), and the ADSP came up 10.9 s after its image. The live
  start of 2026-12-02 had one such timeout, the ADSP up 5.5 s after its image. No installed start has shown the
  line; not traced.
- Windows names the DSPs' device-tree images `adsp_dtbs.elf` and `cdsp_dtbs.elf`, which the Denali tree, mainline's
  included, does not request: the support RPM links `adsp_dtb.mbn.xz` and `cdsp_dtb.mbn.xz` to them, and
  `90-sp11.conf` puts the directory into the initramfs. Without the firmware files dracut reports the two links as
  dangling and the initramfs has no DSP firmware (host, 2026-11-30).
- Fedora's tool (21; upstream's 22 as well) looks for a Windows partition before it reads `-d` and stops with
  "Failed to find windows partition" without one: step 32 shows it an `lsblk` that lists one. It chooses the
  firmware directory by the device tree's exact `model` and knows only `Microsoft Surface Pro 11th Edition (OLED)`
  and `(LCD)`: the 5G tree's own `(OLED, 5G)` stopped it with "Device is currently not supported" (host run,
  2026-11-30). Since 7.3.6 revision 2 the 5G tree keeps the OLED tree's model (patch 0118).
- On the device with revision 2 (2026-11-30) the tool ran through and the next boot came up as before. Its package
  also holds `*.jsn` files, which the in-kernel pd-mapper (`CONFIG_QCOM_PD_MAPPER=m`) does not read, and
  `qcdxkmsucpurwa.mbn`, the purwa zap shader, which no Denali tree requests; the helper takes neither. On the LCD
  model Windows has no 8380 shader or video image: `docs/lcd.md`.

## Audio

- The topology is Fedora's: `qcom/x1e80100/X1E80100-Microsoft-Surface-Pro-11-tplg.bin.xz` of linux-firmware
  20261124 (audioreach-topology v1.0.5), in `qcom-firmware` from that version on. It gives the speakers
  (MultiMedia1), the microphones (MultiMedia2, through the VA macro) and two DisplayPort outputs, and has no
  speaker protection. The kernel takes a plain file name before a compressed one, so no plain file may lie there.
- The support RPM carries the same file (step 30's `xz --check=crc32` gives the package's file byte for byte), and
  `sp11-ucm-apply` installs it under the package's name where `qcom-firmware` is older, as in Fedora 45's live
  image (20260916); the package's update then replaces it.
- The UCM profile is alsa-ucm-conf's for the Surface Pro 11 (`cdf579d87046`, `4e33ff1489b0`; in no release, so not
  in alsa-ucm 1.2.16.1), carried as `SP11*.conf` with two changes. Mainline's machine driver limits `SpkrLeft` and
  `SpkrRight PA Volume` to 6 (0 dB) while there is no speaker protection; patch 0047 removed the limit up to 7.3.6
  revision 2 (the device reported `max=31`), and patch 0119 restores it from 7.3.8 revision 1 (`max=6` on the
  device, 2026-12-07). Upstream's profile makes that control PipeWire's hardware volume and writes 12 into it; the
  package's writes 6 and names no hardware volume, so PipeWire's volume stays in software below that gain.
- `sp11-ucm-apply` replaces alsa-ucm's `conf.d/x1e80100/x1e80100.conf` (a link; no entry for the Surface Pro 11
  in 1.2.16.1) with a matcher of one entry for both SKUs (as in alsa-ucm-conf's own entry; the pipeline reads the
  expression from that file), and runs again on an `alsa-ucm` trigger.
- `amixer -c N` opens `sysdefault:N`, which the profile's `ctl-remap` turns into a remapped control set without the
  card's own names ("Cannot find the given element"); the card's raw controls, as the profile sets them, are read
  with `amixer -D hw:N`, as `sp11-diag` does.
- Measured with these files on 2026-12-01 (kernel 7.3.6 revision 2, a probe before support 4.3): three playbacks
  with no kernel line beyond the amplifiers' stream setup, both amplifiers attached; PipeWire's profile
  `HiFi (Mic, Speaker)`, the DisplayPort devices dropped (the tree has no such links); speech at -21.5 dBFS rms
  through the VA path as through the TX path before, the quiet stretches about 10 dB lower. The amplifier gain is
  27 dB below the earlier profile's; at 100 % the speakers were loud enough (owner).
- Up to support 4.2 the package carried ooaklee's `sp11-audio-v19c` topology, a protected graph with VI and CPS
  feedback that patches 0044 to 0047, 0049's links and 0050 serve, and its profile: the amplifier gain at 24, the
  microphones through the TX macro. Fedora's graph does not take that path, which the kernel chooses by the
  graph's pull-mode module and protected calibration (`q6apm.c`).
- That graph also ran a tuning filter, a limiter and three volume stages; Fedora's has a decoder, converters and
  one volume stage at unity. The filter (MSIIR instance `0x48a1` of the topology, decoded 2026-12-01) is per
  channel a peaking cut at 500 Hz (Q 3.3, -1 dB), a peaking cut at 3.8 kHz (-10 dB; Q 1.8 left, 1.52 right) and a
  high shelf (5.85 kHz, Q 0.707, +1 dB), with -2 dB on the left and -1 dB on the right; those bands match its
  coefficients within 0.06 dB. A second MSIIR (`0x489e`) is at unity.
- Support 4.3 runs those bands in PipeWire: `51-sp11-speakers.conf` in WirePlumber's `wireplumber.conf.d` gives
  the sink `alsa_output.platform-sound.HiFi__Speaker__sink` an `audioconvert.filter-graph.0` of PipeWire's built-in
  biquads. No other output passes it and no device is added (a filter-chain sink with `filter.smart` works as
  well, but shows as a second output). Setting the property to an empty string on the running sink removes the
  filter; a sink's monitor ports carry the signal before it.
- Measured on the build host (PipeWire 1.6.9, WirePlumber 0.5.18, eleven tones from 100 Hz to 16 kHz): the graph
  gives the bands' response within 0.01 dB in a stream's and in a sink-direction node's audioconvert, and
  WirePlumber's rule code hands it to a node of that name only. The speakers' acoustic response is not measured.
- On the device (support 4.3's two rounds, 2026-12-01, kernel 7.3.6 revision 2, PipeWire 1.6.12): the first start
  after 4.2 had the gain at 6 before the first sound, where it was 24; eight playbacks, three after a deep sleep,
  each with both amplifiers' `SP11 speaker playback stream` line and no fault or SoundWire error line; speech at
  -26 dBFS rms through the VA path. The sink carried the graph from its creation, with no error line, and the
  speakers sound better with it than without (owner).
- Setting the graph on the running ALSA sink (`pw-cli set-param`) logs `spa.alsa: can't copy value for
  'audioconvert.filter-graph.0' (max 511 bytes)`: the ALSA plugin parses the same parameter into a 512-byte buffer
  and skips what does not fit (`alsa-pcm.c`). The sink's properties listed the graph afterwards.
- The machine driver limits `WSA_RX0/RX1 Digital Volume` to 81 (-3 dB), as mainline's does; both read 81 with
  either profile. `lpass-wsa-macro.c` writes the interpolator's digital volume again once its clock runs (upstream
  `b2047b8cadad`, in 7.2.11), so the value applies at playback start.
- The profile's `BootSequence`, alsa-ucm-conf's `wsa-macro/init.conf`, sets `WSA_RX0 Digital Volume` to 84: this
  card names the control `WSA WSA_RX0 Digital Volume`, and 84 is above the limit. Where it runs, at a start
  without saved mixer state, `alsa-state` logs `Unable to execute boot sequence`; in the live session of
  2026-12-02 the gain was at 6 before the first sound, and both speakers played.
- After the last sound (the sources of 7.3.3 revision 4, not timed on the device): WirePlumber closes the
  playback device after 5 s, its default, and 3 s later the two WSA8845 amplifiers and their SoundWire controller
  `6b10000.soundwire` suspend at run time, which stops the bus clock. The next device open starts it again. The
  SP11 profile of `wsa884x.c` programs an amplifier once per boot and expects it to report detached and attached
  around a clock stop: it switches the register cache to cache-only at the detach and syncs it at the attach
  (`wsa884x_update_status()`).
- The amplifier's resume and a detach, reported from the controller's interrupt thread, are not ordered (the 7.2.15
  and 7.3.3 trees). A detach reported before the resume leaves the register map in direct mode while the amplifier
  is off the bus, the state caught on 2026-11-15 (below). One reported between the resume's
  `regcache_cache_only(false)` and its `regcache_sync()` fails the resume since 7.3 (the sync refuses a cache-only
  map with `-EINVAL`) and with it the device open; no boot has shown that. The controller's driver gets no status
  back for a register write (`qcom_swrm_cmd_fifo_wr_cmd()`).
- The WSA macro's clocks: on upstream's PM-clock code (since 7.3.3 revision 1, `docs/kernel.md`, Rebase) the macro
  releases all four of its clocks 100 ms after the controller's suspend; the 7.2 kernels held its two LPASS core
  votes (`macro`, `dcodec`) from the probe on, sleeps included.
- Since 7.3.3 the kernel log holds lines of the bus's restarts that no log of 7.2 has; in 38 boots of 2026-11-10 to
  14 (revisions 2 to 4, 39 playbacks): `SWR bus clsh detected` in 7, `Parity error detected` for both amplifiers in
  3, the controller's failed enumeration (`SWR unknown interrupt value: 2048`) in 2.
- A patch posted upstream on 2026-10-07, unmerged on 2026-11-14, "soundwire: qcom: wait for the interrupt thread
  before gating the clock", names these lines: the controller's suspend gates the bus clock while its interrupt
  thread still runs, and the next restart ends in a clash, parity errors or a failed enumeration that leaves an
  amplifier off the bus until a reboot. The controller's suspend, resume and interrupt handler are the same in
  7.2.15 and 7.3.3.
- The LPASS pin controller (`6e80000.pinctrl`; its gpio12 is the amplifiers' shutdown line) takes the same two
  votes, on both series only around its register accesses: its run-time callbacks are `pm_clk_suspend` and
  `pm_clk_resume` over its clocks `core` and `audio` (`pinctrl-sm8550-lpass-lpi.c`). `on` in its `power/control`
  holds the two votes without a kernel change.

### Speakers silent after a quiet period (support 3.11)

- Seen with 7.3.3 from 2026-11-08 on, not on 7.2: after a time without sound the speakers stayed silent while the
  stream ran (PipeWire sent it to the built-in sink and the DSP took its data); a reboot brought them back.
- Caught on 2026-11-15 (revision 4): a restart of the stopped bus logged `SWR bus clsh detected`, and both
  amplifiers stayed off the bus (`status` UNATTACHED) while awake; a later restart logged the two parity lines and
  brought them back.
- An amplifier that is off the bus answers every read with `0x21`, and the controller reports no failed write: the
  driver, its register map in direct mode, wrote into nothing and read the power stage's status as a fault.
  `PA fault: sta0=0x21 sta1=0x21 err0=0x21 err1=0x21` and `PA recovery failed ... amplifier left disabled` mark an
  amplifier that does not answer.
- While it sleeps on the stopped bus an amplifier reads `Attached`. Reading its bus registers in debugfs restarts
  the bus as a playback does: on 2026-11-14 both amplifiers were off the bus 1.6 s after such a read, without a
  kernel line.
- The restart test of 2026-11-15 (revision 4): 112 restarts of the stopped bus with the kernel's clock handling and
  112 with the pin controller held awake, by turns, both amplifiers watched every 2 ms. With the kernel's handling
  the amplifiers left the bus for 2 to 4 ms at 7 restarts, one of them with the clash line and one with the parity
  lines; with the votes held, at none.
- Support 3.11 holds the two votes: `78-sp11-speakers.rules` sets the pin controller's `power/control` to `on` when
  the device appears. Since then: six boots, 63 playbacks, 80 device opens and four sleeps without one of the lines,
  a night at 0.26 W (`docs/sleep.md`), no silence in two days of use (owner). Without the rule the fault came once
  more, minutes after the restart test.

### A crackle at the first sound after a night's sleep (open)

- 2026-11-16, revision 4 with support 3.11: the first stream after 11.8 hours asleep, 15 s after the wake, restarted
  44 times within 5 s while PipeWire recovered from underruns (`snd_pcm_avail after recover: Broken pipe`), heard as
  a low crackle; every later stream played. Not after the short sleeps of the same days; the owner recalls the same
  crackle after earlier wakes, and the speaker check kit's history lists such a burst as `pw-xrun`.

## Wi-Fi

- WCN7850, PCI 17cb:1107, `qmi-board-id=255`; `disable-rfkill` is in the Denali DTS. Fedora's `board-2.bin` has
  no exact entry, and the driver then loads `board.bin`, the data of one board.
- From support 4.7 the device writes that file: `sp11-wifi-board` copies the 17cb:3378 entry, which `sp11.env`
  names, out of the installed `atheros-firmware`'s `board-2.bin.xz` to `board.bin` beside it. The package's rpm
  trigger on `atheros-firmware` runs it when either package is installed or updated, and step 50 runs it in the
  live root. The package lists the file as one it creates (`%ghost`): an upgrade keeps it, an erase removes it.
  Without the entry the helper fails with a message and leaves an existing file as it is. In the live start of
  2026-12-02 Wi-Fi connected with the file step 50 wrote.
- Up to 4.6 the package shipped the file, copied at its build (`ath12k-bdencoder` up to 4.5). The firmware's
  licence allows redistribution "in binary form, without modification", so the package that Copr would publish
  holds no piece of it. The entry is the same in `atheros-firmware` 20260916, 20261019 and 20261124.
- On the device (support 4.7, 2026-12-01, kernel 7.3.6 revision 2, `atheros-firmware` 20261124-1): the upgrade
  from 4.6 and a reinstall of `atheros-firmware` each wrote the file anew, with the checksum 4.6's file had; its
  label is `unconfined_u:object_r:lib_t:s0`; Wi-Fi connected after the restart.
- After a boot or a wake (every deep sleep restarts the firmware) the firmware starts in world roaming. Without a
  known country NetworkManager's first scan takes 16 s, because the firmware's own country scan (802.11d) sets `DE`
  about 7 s into it; with the country known a full scan of the 102 channels (none limited to passive scanning) takes
  8.5 s, association 0.3 s and DHCP 3 s (7.2.11 revision 8, 2026-10-29). A country from user space (`iw reg set`)
  reaches ath12k only with `ATH_REG_DYNAMIC_USER_REG_HINTS`, which needs `CFG80211_CERTIFICATION_ONUS`; Fedora sets
  neither.
- The driver keeps the country its 11d scan found (`ar->alpha2`) across the firmware's restart, but re-sent it only
  after a crash recovery. And at a sleep the scan NetworkManager starts as it disconnects is aborted by the link
  going down: the chip's 11d scan stops and reports no country (`00`), which the driver took over as the known
  country.
- Patch 0078 (7.2.11 revision 13): `ath12k_reg_11d_new_cc_event` keeps a known country when the 11d scan reports
  `00`, and `ath12k_mac_start` sends the known country, waits up to 500 ms for the firmware's answer that carries
  it, clears the `regd_updated` gate and applies it before the interfaces exist; without an answer the start goes on
  with a warning. Without the wait and the gate's release the answer is lost: `ath12k_regd_update` applies one
  answer per `regd_updated` cycle, and the interfaces added right after the start re-apply the rules last received.
- With 0078 the first scan after a wake takes 8.5 s and the station is online after 13.2 to 13.5 s, with `DE` and
  the 160 MHz link (2026-11-01; 21 s before). A boot has no country to restore and is online after about 27 s.
- Wi-Fi at boot: since 7.2.13 the WCN7850's power sequencer drives the Wi-Fi enable line (TLMM 117) low at its
  probe, and the PCIe host's pwrctrl powers the chip up right before link training (upstream `dbd674ccf30f`, from a
  Surface Pro 11 whose boots never enumerated the chip; in the SP11 kernel from 7.2.14 revision 1). Before, the line
  stayed as the firmware left it, high, and one boot in twelve on 7.2.11 lost Wi-Fi: the link came up and the chip
  answered its first read, then `link down error during global reset` and `failed to power up :-34`.
- PCIe L1.2 (7.2.11 revision 5, 2026-10-28): the Wi-Fi (`0004:01:00.0`) and NVMe (`0006:01:00.0`) functions report
  snoop and no-snoop latencies of 0 ns (nothing programs them on Qualcomm hosts), below the links'
  `LTR1.2_Threshold` (76800 ns Wi-Fi, 136192 ns NVMe), so the links enter L1.1 and almost never L1.2
  (`/sys/kernel/debug/pcie@1c08000/link_transition_count`: 42408 against 49 entries since boot). Clearing `LTR_EN`
  on the Wi-Fi function (a proposed quirk) or setting the threshold to 0 on both ends (as Windows does) turned every
  L1.1 entry into L1.2 with no warning and no lost connection, but the draw with the screen on stayed within 15 mW
  (6.95 to 6.97 W per 2-minute window). Neither is carried.

## Bluetooth address

- The controller enumerates without an address, and the kernel holds it back as one that awaits its configuration
  until the management command Set Public Address (`0x0039`) names one; the driver's `set_bdaddr` (`hci_qca.c`)
  then writes it. udev starts `sp11-bluetooth-address@hciN.service` when the controller is registered, before
  `bluetooth.service`.
- The controller is still in its setup then, and the kernel refuses every management command for it with
  `Invalid Index` (`hci_mgmt_cmd()`). When the setup ends, `hci_power_on()` sends the event Unconfigured Index
  Added to every socket on the management control channel. `sp11-bt-set-addr`, the package's own Python script
  since support 4.4, opens the channel, asks which controllers already wait (Read Unconfigured Index List), waits
  for the event otherwise, at most 30 s, and sends the command once.
- The address is the one Windows uses: one below the six bytes of the UEFI variable
  `MacAddressEmulationAddress-b7f95555-4ea5-4786-b088-78ba350a1b56`, whose attributes (0x7) make it readable at
  runtime through efivarfs. On the tested unit the variable is one above the Bluetooth address under Fedora and
  under Windows (2026-11-25), and Windows' Wi-Fi address is one below Bluetooth's (2026-11-30); omarchy-pkgs PR
  972 reports the same layout on a second Surface Pro 11.
- Since support 4.1 `sp11-bt-apply` computes it from the six bytes after efivarfs' four attribute bytes;
  `/etc/sp11/bluetooth-address` (`SP11_BT_MAC="AA:BB:CC:DD:EE:FF"`), created by hand, takes precedence. Up to 4.0
  the package carried that file, with the address step 05 read from Windows. The upgrade to 4.1 erases it; a copy
  edited by hand stays as `bluetooth-address.rpmsave`, which nothing reads.
- Up to support 4.3 the helper was ooaklee's `sp11-bt-set-addr.c` (OE commit 69f40d5, no licence), compiled at
  step 30 with its octet order corrected. It repeated the command about once a second until the kernel took it:
  at a start the service logged `short write 0/12` twice, then `set-public-address  status 0x00 (success)`
  (2026-11-10; 2026-11-30, 2 s after its start). With 4.1 `bluetoothctl show` names the controller with the
  address it had with the file, the keyboard's and the pen's bonds stay valid, and a wake from deep sleep does not
  run the service again (2026-11-30).
- On the build host (2026-12-01, kernel 6.18, a virtual `hci_vhci` controller created as one that awaits its
  configuration): the event woke the helper, which sent the list request and then the command once, the same 12
  bytes as ooaklee's helper. The virtual controller cannot take an address, so the kernel refused with
  `Not Supported`.
- On the device (support 4.4, 2026-12-01, kernel 7.3.6 revision 2): the service logged `hci0: public address set
  (its setup ended 1.2 s after this started)` and finished within 2 s of its start. `bluetoothctl show` names the
  controller with the address it had with 4.3, the two bonds stay valid, the keyboard connects before and after a
  deep sleep, and the wake does not run the service again.
- On the device (support 4.8, 2026-12-02): the unit without its start limits and its five-minute timeout logged
  `hci0: public address set (its setup ended 1.0 s after this started)`; the controller kept its address and the
  keyboard connected with its bond.

## Wi-Fi address

- The chip has no address of its own: ath12k reports a placeholder with Qualcomm's prefix `00:03:7F` as the
  permanent address, a different one at every start (four values on four days, 2026-11-12 to 16). Windows gives
  Wi-Fi the address two below `MacAddressEmulationAddress`, one below Bluetooth's (Bluetooth address).
- Networks do not see it. Fedora's NetworkManager package carries `22-wifi-mac-addr.conf` (since Fedora 40), which
  sets `wifi.cloned-mac-address=stable-ssid` for every Wi-Fi device: each connection uses an address generated from
  `/var/lib/NetworkManager/secret_key`, the interface name and the SSID, and scans use random addresses. On the
  device a network kept its address and DHCP lease across starts (2026-11-12 to 16).
- Since support 4.2 `99-sp11-wifi-address.rules` runs `sp11-wifi-apply` as the driver adds the interface (`wlan0`,
  PCI 17cb:1107); it sets the address two below the variable with `ip link set address` before NetworkManager
  takes the device. NetworkManager keeps that address as the device's initial one (`nm-device.c`): the interface
  shows it while no connection is active, a sleep puts it back, and a connection set to `preserve` uses it.
  `permanent` still gives the placeholder, because the kernel's permanent address comes from the firmware.
- Measured with 4.2 (2026-12-01): udev reported no failure of the helper at the start, and at a deep sleep
  NetworkManager's `reset MAC address ... (unmanage)` put back Windows' address, where it had put back the
  placeholder before (2026-11-13). The permanent address stayed the placeholder, and the connection kept the
  address it had with 4.1, after the start and after the wake.
- The rule passes `$name`, not `%k`: systemd 262 fills in RUN's arguments as it reads the rules and renames the
  interface after them (`udev-rules.c`, `udev-event.c`; udev(7) says otherwise). On the build host's systemd 262 a
  dummy interface renamed by a `.link` file gave the RUN program `name=sp11renamed kernel=sp11t0`, and `ip` set
  its address from the empty environment udev passes (2026-12-01).

## Pen

- Unmodified upstream iptsd 3.1.0 (`a83bc1232f7096f8b33b50fdbda249cd640de670`); the build needs cmake for meson to
  find Microsoft.GSL. It runs on the HIDRAW bridge of `mshw0485_touch` (patch 0043), `hidraw` parent
  `001C:045E:0C83.*`, as `sp11-iptsd@dev-hidrawN.service` started by udev; the kernel's "Microsoft Surface G6 Pen"
  input device is silent by design.
- The sleep hook (`payload/iptsd/sp11-iptsd-sleep`) stops the running instances before a sleep; after the wake the
  hidraw add event starts the daemon again. A hook that also restarts it after the wake and waits, as ooaklee's did
  up to 3.1.0-3, holds every wake for 1.2 to 1.5 s (`docs/sleep.md`, Wake).
- libwacom (from 3.1.0-5): the desktop's tablet settings list only devices libwacom identifies, and libwacom
  2.19.0 rejects iptsd's "IPTSD Virtual Stylus" as "a tablet but not supported". It reads the bus from the input
  device's `PRODUCT` and knows usb, bluetooth and i2c there; the stylus is on `BUS_VIRTUAL` (0006), and a
  `DeviceMatch` takes no `virtual` or `spi` bus either.
- The way in is libwacom's bus override for uinput devices, the udev properties `UINPUT_DEVICE` and
  `UINPUT_SUBSYSTEM`: `serial` is the one value it accepts on that path, and it then looks the device up as
  `serial|0000|0000|<name>`. `payload/iptsd/71-sp11-pen-libwacom.rules` sets the two properties on the stylus of
  both digitizers.
- `payload/iptsd/sp11-surface-pro-11.tablet` (installed under `/usr/share/libwacom`) matches both names as a
  274 x 184 mm tablet built into the display. Without it the override alone gets libwacom's stock
  `serial|0000|0000` entry, "Wacom Serial Tablet WACf004" (libwacom 2.19.0 on the host, 2026-11-27). The package
  does not require libwacom: the directory is `libwacom-data`'s, and without libwacom the file is inert.
- On the tested unit (2026-11-28, libwacom 2.19.0, GNOME 51): `libwacom-list-local-devices` lists "Microsoft Surface
  Pro 11", bus `serial`, on the stylus's event node with the general pen and its eraser, also after a wake created
  the device anew; the kernel's G6 Pen node stays unsupported. GNOME Settings shows the tablet in its Graphics
  Tablets panel ("Tablet mounted on laptop panel": tablet mode, monitor mapping, calibration) without a new login,
  and the General Pen's settings (tip and eraser pressure, two buttons, though the Slim Pen 2 has one) once the pen
  has been used. libinput's `Left-handed` for the stylus is `n/a`, as for any tablet libwacom knows and does not
  list as reversible.
- The `045E:0C80` name was checked by the pull request's author on that model (2026-11-26), not on the tested
  unit.
- Known issue, recovering by itself: about 10 s into a boot the touch driver can log `invalid HID-SPI
  header=09 00 00 05 ready=1` and `host HID-SPI fault #1 ret=-71; scheduling cold recovery`. Those four bytes are
  the acknowledgement of the driver's own `SET_FEATURE` 0x05, which its initialization had read 0.4 ms earlier:
  the first interrupt read met it again, with the interrupt line still asserted after the driver's settle of 100
  to 200 µs. The driver resets the controller, and the HIDRAW bridge is ready 1.0 s later than in other boots.
  Seen on 2026-11-03 (7.2.15 revision 1) and 2026-11-16 (7.3.3 revision 5); touch and pen worked after it.

## Power supplies and battery

- Supplies (`sp11-diag`): `ADP1` (Mains, the Surface Aggregator's `surface_charger`), `qcom-battmgr-ac`, `-bat`,
  `-usb` and `-wls` (pmic_glink's battery manager) and per USB-C connector `ucsi-source-psy-pmic_glink.ucsi.0N`
  (USB); `surface_battery` loads but patch 0048 keeps it from binding.
- The three battery fixes of 7.2.11 revision 2 are upstream's own from 7.3.6 on (the supplies' change notice from
  7.3.4, the capacity `f7c62ebfd912`, the full state `6c8098e04ee4`): the battery has `capacity` and UPower takes
  its percentage from it; a full battery on external power reads `Full`; unplugging or plugging in a USB-C charger
  sends a `change` uevent for `qcom-battmgr-usb`, and UPower's `on-battery` follows at once. Upstream's versions
  on the device (7.3.6 revision 1, 2026-11-29): the charge read, `Discharging` then `Charging` on plugging in.
- Not checked on the device since those patches: a full battery, and the Surface charger (`qcom-battmgr-ac` online,
  the `ucsi` supplies offline), which before them sent no uevent of its own on unplugging, so UPower kept
  `on-battery: no` until the next resume.

## Video codec

- Iris (patch 0075): `qcom-iris-decoder` and `qcom-iris-encoder` appear as V4L2 devices, and GStreamer 1.28.7
  registers `v4l2vp9dec`, `v4l2h264dec`, `v4l2h265dec`, `v4l2av1dec`, `v4l2h264enc` and `v4l2h265enc`. A 720p VP9
  clip (profile 0) decoded in hardware to the same 120 frames as libvpx in 0.44 s; a VP9 clip without an explicit
  format comes out as 12-bit 4:4:4 (profile 3).
- Clips made by the hardware H.264 and H.265 encoders carry colorimetry `2:4:5:4` (the H.264 one also level 1 at
  720p), which is not in the list GStreamer probes for the decoder, so `v4l2h264dec` and `v4l2h265dec` refuse them
  (`not-negotiated`). Relabelled `bt601` (`capssetter`), the H.264 clip decoded to 120 frames in 0.43 s, among
  them all 60 that Cisco's `openh264dec` put out, and the H.265 clip to 120 distinct frames in 0.44 s.

## USB-C data

- A USB 3 stick (SanDisk 3.2Gen1) runs at 5000 Mb/s on both ports, plugged either way (`normal` or `reverse` in
  `/sys/class/typec/portN/orientation`), since 7.2.15 revision 1 (patch 0081, 2026-11-03).
- Port 0 is `a600000.usb` behind the PS8830 retimer on `i2c@b8c000`, port 1 `a800000.usb` behind the one on
  `i2c@b9c000` (both at address 0x08). The retimer binds its lanes by its orientation bit alone: with the bit
  cleared it finds no pair (`RxDetect`).
- The retimer must be told of the connection before its mode. The kernel wrote its final configuration (0x23:
  connected, reversed, USB 3) as its first word after the reset, while Windows writes 0x01 (connection present)
  first and the mode 30 ms later. Given the final word at once, the retimer passed the orientation on to the QMP
  PHY, but with the plug reversed no USB 3 link trained: the root port sat in `Polling` and the USB 2 port stayed
  unconnected. Replaying Windows' two writes on the live retimer of a stuck port brought the link to `U0` within a
  second. Patch 0081 makes `ps883x` write the two steps whenever the retimer comes out of reset; a mode change on an
  existing connection is written at once (`docs/kernel-patches.md`).
- On 7.3.5 revision 3 USB-C carries no data until the ADSP driver runs (2026-11-23): started with
  `module_blacklist=qcom_q6v5_pas`, both xHCI controllers came up but the stick enumerated on neither port, either
  way round, not even at USB 2. The live media of 7.2.15 revision 1 had booted from USB with the ADSP blacklisted
  (2026-11-03) on the same UEFI version, so the dependency came with a kernel change between the two; its cause is
  not found. The retimer driver holds the retimer in reset from its probe until a Type-C notification, which comes
  from `pmic_glink` on the ADSP, in both kernels.

## TPM

- Microsoft Pluton (`tpmtool getdeviceinformation` under Windows: manufacturer `MSFT`, vendor `Pluton.TPM.Q`), a TPM
  2.0 with PCRs in the SHA-256 bank only. Linux reaches it through the TrustZone application `qcom.tz.mssecapp`: the
  driver for that path, `tpm_qcom_mssecapp` (patches 0111 to 0113, from 7.3.5 revision 2), gives Fedora `/dev/tpm0`
  and `/dev/tpmrm0`.
- The TPM core sends `TPM2_Shutdown` at every restart and poweroff, which this TPM refuses (Under Linux, below). The
  kernel arguments still carry `systemd.tpm2_wait=0`.
- The ACPI `TPM2` table (OEM `QCOM`) names start method 14 and a CRB control area at `0x81f10000`, without
  parameters, and the DSDT has no TPM device. The TCG ACPI specification 1.5 lists 14 as "Reserved for future
  Memory Mapped I/O Interface"; Linux's `include/acpi/actbl3.h` defines 13 (Pluton's CRB on other PCs) and 15
  (Arm FF-A), not 14.

### The path through TrustZone

- Windows' `tpm.sys` maps start method 14 to a command response buffer (CRB, TCG PC Client Platform TPM Profile)
  whose start signal is a request to `qcom.tz.mssecapp` until Windows' secure-processor driver is up, and goes over
  that driver's channel afterwards. Qualcomm's `QcTrEE.sys` sends the request as the TrustZone call that
  `qcom_scm_qseecom_app_send()` makes (function 48/0/1). Read from Windows' drivers on 2026-11-22.
- `qcom.tz.mssecapp` is loaded while Linux runs, as are `qcom.tz.winsecapp` and `qcom.tz.mfgmodemgmt`.
  Qualcomm's own `qcom.tz.tpm` is not, and has no device under Windows (name lookups from a kernel module,
  2026-11-21): the Linux driver for `qcom.tz.tpm` that was in review upstream in 2026-11 does not fit this unit.
- Each request is one 32-bit command ID, answered at offset 8 of the same buffer. `0x4007`: the interface version
  (status, the ID echoed, `0x00010000` for 1.0). `0x4004`: the CRB (the ID echoed, size, 64-bit physical address,
  status). `0x4003`: run the command in the CRB (the ID echoed, status).
- `0x4005` unloads the application; Windows sends it once its own channel is up. The CRB's cmdReady and goIdle
  never reach TrustZone: `QcTrEE.sys` clears them itself.
- A command: Windows copies it into the CRB, requires the status register to be 0, writes 1 to the start register,
  sends `0x4003`, waits for the start register to clear and reads the response. It also registers the CRB with
  TrustZone as shared memory; the Surface's kernel runs TrustZone memory in the generic mode, without that.

### On the device

- 2026-11-22, 7.3.5 revision 1 with Secure Boot off, a read-only probe module: version 1.0; the CRB at the ACPI
  table's `0x81f10000`, size `0x3000`, outside System RAM; the 48-byte control area, the command buffer right after
  it and the response buffer after that, `0x1000` each.
- 7.3's `hamoa.dtsi` reserves nothing there (7.2's tree had `tpm-control@81f10000`, `no-map`); the range is outside
  System RAM all the same, which the driver checks before it maps it.
- The first command took 41 ms, the next ones 7 to 9 ms, and the start register was already clear when `0x4003`
  returned: the request returns when the command is done.
- TPM2_GetCapability and TPM2_PCR_Read answered with response code 0 and as under Windows: the manufacturer and
  vendor, PCRs in the SHA-256 bank only, the four persistent handles Windows sees, PCR 0 as in Windows' log.
- `qcom_tzmem_alloc()` rounds every request up to a page. One buffer per request, the command ID at 0 and the
  answer at 8, from a pool set up like the `qcom.tz.uefisecapp` driver's, works; two buffers from a pool of one
  page failed with -12 before any call reached TrustZone.

### Under Linux

- On the device (2026-11-22, Secure Boot on): `systemd-analyze has-tpm2` answers `yes`; PCRs 0, 7 and 9 read through
  the driver (`/sys/class/tpm/tpm0/pcr-sha256/`) equal the replay of the kernel's event log
  (`binary_bios_measurements`, 22936 bytes), PCR 0 as in Windows' logs. PCR 0 read the same after a deep sleep and
  after a restart; neither the driver nor the TPM core logged a line.
- The TPM kept the four persistent keys Windows keeps and no other, and Windows afterwards found it ready, not
  locked out, with Windows Hello as before.
- The driver is built in (`CONFIG_TCG_QCOM_MSSECAPP=y`), so the TPM is there for the initramfs. It registers a
  synchronous chip: `send()` copies the command in, sets the start register, sends `0x4003` and reads the response
  once the start register is clear. It has no power management callbacks, as `tpm_ftpm_tee` and `tpm_svsm` (the TPM
  core then sends nothing at a suspend), and sends no `0x4005`.
- It binds while the SCM device probes, from the deferred probes that `deferred_probe_initcall` waits for. Traced at
  boot (function_graph, 2026-11-23): of the probe's 3.09 s the first `TPM2_SelfTest` after the firmware takes 2.87
  s, the other commands 8 to 40 ms each, the null-hierarchy key of Fedora's `CONFIG_TCG_TPM2_HMAC=y` 0.15 s with its
  context save and flush; at runtime the self test takes 0.03 s. Registered in the probe (revision 2), the TPM held
  init back 3 s (`Run /init` at 3.72 s).
- From revision 3 (0113) the probe queues the registration on `system_dfl_long_wq` and returns: the kernel runs init
  at 0.63 s and the TPM arrives at about 4.3 s, in the initramfs (2026-11-23). An asynchronous probe would not help:
  `kernel_init()` waits for all async work (`async_synchronize_full()`) before it runs init. The initramfs's PCR 11
  measurement still runs with the TPM: PCR 11 is the stub's value extended with `enter-initrd`, `leave-initrd`,
  `sysinit` and `ready`.
- Windows sends no `TPM2_SelfTest`: `tpm.sys` holds no such command, and `TpmTransport::DispatchCommand` waits and
  sends a command again when the TPM answers `TPM_RC_TESTING`, so Pluton tests an algorithm when a command first
  needs it (read from `tpm.sys`, 2026-11-23). Linux's TPM core sends `TPM2_SelfTest` at every registration
  (`tpm2_auto_startup()`).
- The hardware still comes up about 3 s late (the touch controller's SPI at 4.36 s, 1.44 s without the TPM driver).
  `qcom_scm` runs every QSEECOM call under one mutex (`qcom_scm_qseecom_call_lock`), the self test is one such call,
  and the EFI variables go through QSEECOM too (`qcom.tz.uefisecapp`): systemd's first EFI variable reads after init
  wait for the self test, and the initramfs's journald starts at 3.88 s (0.97 s without).
- This TPM answers `TPM2_Shutdown` with `TPM_RC_FAILURE` (0x101) and refuses every command after it until a
  reset (a software TPM goes on, as the specification has it). The kernel sends it at every restart and poweroff
  and when the driver is unbound: harmless before a reset, but an unbound driver cannot bind again (2026-11-22).
- Up to support 3.16, one SELinux denial per boot: `systemd-tpm2-setup` (`init_t`) may not write
  `/run/log/systemd/tpm2-measure.log` (`syslogd_var_run_t`). Fedora's dracut 111 puts no
  `systemd-tpm2-setup-early.service` into the initramfs, so the unit runs in the root under SELinux and opens the
  log before it finds it may not create NvPCRs; the refused write recorded nothing (systemd 262.1's source). Support
  3.17's drop-in (`ConditionPathExists=/etc/initrd-release`) keeps the unit to the initramfs, and nothing in systemd
  262.1 reads the SRK copies in `/run` that only it writes: the unit is skipped and no denial is logged
  (2026-11-23).
- Checked against Fedora's updates on 2026-12-02 (selinux-policy 45.26, systemd 262.2, dracut 111-5, in a copy of
  the live root): the policy still gives `init_t` no write on a `syslogd_var_run_t` file, dracut still leaves the
  unit out of the initramfs, and the stop lines of the two `pcrphase` units are the ones the drop-ins below copy.
  The three drop-ins stay.

### Measured boot and the disk

- Windows keeps every boot's event log in `C:\Windows\Logs\MeasuredBoot`. PCRs 0 to 3, 5 and 6 of a Fedora start
  equal those of Windows' starts before and after it (2026-11-22). PCR 7 follows the Secure Boot state; switching
  Secure Boot off and on again restored its value.
- PCR 8 stays empty: Fedora's GRUB measures nothing on this unit. PCR 9 holds the kernel EFI stub's command line
  and initramfs events. With Secure Boot off (Fedora's own entry) PCRs 11 to 13 stay empty; with Secure Boot on
  the signed image's stub measures into PCRs 11 and 12, and systemd extends PCR 11 after it (2026-11-22).
- A start through a signed entry extends PCR 9 twice, by the kernel's EFI stub: with the SHA-256 of its command
  line as UTF-16LE with the terminating NUL (`LOADED_IMAGE::LoadOptions`), then with that of the initramfs
  (`Linux initrd`). The event log of a start on 2026-11-23 holds the two events, the first with the digest of that
  start's command line, and they replay to the value in `/sys/class/tpm/tpm0/pcr-sha256/9`, which prints upper
  case.
- The second digest is that of the one initrd the image's stub hands the kernel. Where the firmware offers a
  random source, systemd-stub 262.1 keeps a boot secret (the firmware variable `LoaderBootSecret`, which only
  the firmware's stage reads, and `loader/boot-secret-mixin` on the ESP beside `loader/random-seed`) and appends
  an archive of 408 bytes that holds the derived secret as `/.extra/boot-secret`. The digest then covers the
  initramfs, zero bytes up to a multiple of four, and the archive; without a random source it is the file's.
- dracut's initramfs copies the secret to `/run/systemd/stub/boot-secret`, which root reads. In QEMU with a
  software TPM both forms gave the TPM's PCR 9, and two starts on one disk and variable store had one secret and
  one PCR 9 (the signed image's stub, GRUB 2.12-83, 2026-12-09).
- On the unit a signed start has the secret, and the ESP holds `loader/boot-secret-mixin` and
  `loader/random-seed`, 32 bytes each. The log's second PCR 9 event was not the initramfs file's digest, and the
  value of the command line and the file alone not the start's PCR 9. The value with the archive was, for the
  running start and for the next one, computed before the restart: the secret stays from start to start
  (2026-12-09).
- The kernel finds the firmware's event log at every start (`efi: ... TPMEventLog=...`).
- IMA starts before `qcom_qseecom` sets up its clients: `ima: No TPM chip found, activating TPM-bypass!` 0.3 ms
  before `setting up client for qcom.tz.uefisecapp`, in every boot with a kernel log on record.
- systemd 262 runs its TPM units (`systemd-tpm2-setup`, the `systemd-pcr*` measurements) only when systemd-stub
  measured the kernel into PCR 11 (`ConditionSecurity=measured-os`). `systemd-tpm2-setup` then takes the storage
  key at `0x81000001` and the endorsement key at `0x81010001`, which Windows keeps, and creates either only for an
  empty handle; it allocates no NvPCRs from an image without a PCR public key (systemd 262.1's source). On the
  Secure Boot route the units ran on 2026-11-22: `SRK already stored in the TPM.`, `Skipped 4 NvPCR(s)`.
- The TPM is shared with Windows: a sealed LUKS key lives in the LUKS header under Windows' storage key, and wrong
  PINs would count against the lockout counter Windows Hello uses.
- `sp11-tpm-reenroll.service`'s enrolment left the TPM's stored objects and the disk's other partitions as they
  were (systemd 262.1 against a software TPM, loop disks, 2026-12-09): with the storage and endorsement keys
  Windows keeps, no new persistent handle and no NV index, and every byte of the partitions before the LUKS one
  (an ESP alone; an ESP, Windows' reserved and data partitions). An empty TPM got the storage key at `0x81000001`
  from the first enrolment, by hand. Three unlocks refused for PCR 9 left the lockout counter at 0.
- The tested installation's root is btrfs in LUKS2 (`aes-xts-plain64`, 512-bit key), opened in the initramfs about 2
  s after the passphrase. A key sealed in the TPM and bound to PCR 7 alone (key slot 1, 2026-11-23 to 12-05) opened
  it in about 1.3 s without a prompt with `tpm2-device=auto` in `crypttab`, also under a new kernel's image signed
  with the same key, and `systemd-tpm2-setup` found the TPM's storage root key unchanged (2026-11-23 and 24).
- Since 2026-12-05 a key bound to PCRs 7, 9 and 15 opens it, PCR 15 given as zero, with `tpm2-measure-pcr=yes` in
  `crypttab` and `root=/dev/mapper/luks-<uuid>` (`docs/secure-boot.md`, What it protects). Two starts of the entry
  it was enrolled in opened the root without a prompt, 1.5 s after `systemd-cryptsetup` started, so PCR 9 was the
  same from one start to the next and PCR 15 zero at the unlock. A start with an argument added in GRUB's editor got
  `TPM policy does not match current system state` and the passphrase prompt (systemd 262.2), and so did the first
  start after the firmware helper had rebuilt every initramfs; enrolled again in that start, in key slot 1 in place
  of slot 2, the key opened the next start without a prompt (support 4.13).
- systemd 262 tries the TPM token only when `crypttab` names `tpm2-device=`. A TPM that is not there yet is
  waited for, up to `token-timeout` (30 s), only when the firmware or the boot loader reports one: the signed
  image's stub sets `LoaderTpm2ActivePcrBanks`, while the device-tree start has no ACPI `TPM2` table. A policy that
  does not match (`TPM policy does not match current system state`) and a timeout both lead to the passphrase
  prompt. `systemd.tpm2_wait=0` stops only `tpm2.target` from being a synchronisation point (systemd 262.1's
  source; the refusal and the wipe run against a software TPM).
- At a poweroff `systemd-pcrphase.service` measures `shutdown` and `systemd-pcrphase-sysinit.service` `final` into
  PCR 11, both with `FailureAction=reboot-force`. On 2026-11-23, after a deep sleep 30 s into a start, the TPM
  answered systemd-pcrextend's TPM2_Startup with `TPM_RC_FAILURE` (0x101) until the next start: the login's
  measurement (`systemd-pcrlogin@`) and both stop measurements failed, and every poweroff became a restart.
- Drop-ins of support 3.21 (`shutdown`) and 3.22 (`final`) ignore the failure of these two stop measurements;
  nothing here reads PCR 11. What made the TPM fail is open: after the other sleeps, the last a 31 s one two minutes
  into a start, it answered as before them (2026-11-24). On 2026-11-30 the login's measurement failed the same way
  (`Failed to create TPM2 context: State not recoverable`) 54 s into a start without a sleep, after the TPM had
  opened the root in it; the next start was clean.
- On 2026-12-02 (support 4.8, systemd 262.2) it failed that way again: the login's measurement in the first half
  minute of a start without a sleep, and the measurements of two later root sessions of that start.
- The kernel's object interface to TrustZone (`qcomtee`) is up under Linux and reports its QTEE version at every
  start.

## The DSP on the live media

- The live initramfs starts the ADSP as the installed one does, before the root is looked for (support 3.18): Fedora
  45's dracut module `qcom-adsp` modprobes `qcom_q6v5_pas` from a pre-udev hook, and the support RPM's dracut
  drop-in installs the Denali firmware (from 4.0 the package step 32 builds). On 7.3.5 the stick is not found
  otherwise (USB-C data, above). On 2026-11-23 the ADSP was up 5.8 s into the live start, the stick enumerated at
  5000 Mb/s at 6.9 s and the live root was mounted at 10.9 s; sound and the battery level worked live. An ADSP
  restart resets USB-C, which the live system runs from.
- With support 4.0 (2026-11-30) the live start took the firmware package's compressed images: the ADSP was up at
  17.4 s, after the two timeouts in Firmware, the stick enumerated at 13.1 s and the live root was mounted at
  13.9 s. Both DSPs ran, and the speaker protection and the battery reading worked live.
- With support 4.9 and `sp11-sensors` 1.16 (2026-12-02) the ADSP was up 11.7 s into the live start. Both DSPs
  ran; the Bluetooth and Wi-Fi addresses, Wi-Fi, mobile data, both speakers and the sensors worked live.
- Media before support 3.18 booted with `modprobe.blacklist=qcom_q6v5_pas rd.driver.blacklist=qcom_q6v5_pas`;
  Anaconda makes `/etc/modprobe.d/anaconda-denylist.conf` from the first argument, and up to support 4.7 the
  kernel-install plugin and `sp11-first-boot.service` removed that file and the arguments (`module_blacklist=`
  would avoid the file but spams `pr_err`). From 4.8 nothing removes it: the media pass no such argument, and a
  file from an argument typed at the installer's boot prompt stays.

## Windows in GRUB

- `/etc/grub.d/29_sp11_windows` with `/usr/libexec/sp11/sp11-grub-modules`, which copies `chain.mod` and its
  dependency closure from `moddep.lst` into `/boot/grub2/arm64-efi` on every grub2-mkconfig and on an RPM trigger
  on `grub2-efi-aa64-modules`.
- Fedora's aarch64 GRUB image has the `chainloader` command built in from 2.12-82 on (the package's changelog,
  2026-10-02). Fedora 45's release carries 2.12-81, so the live image and a fresh installation have that build
  until the first GRUB update. In QEMU with Secure Boot off (2026-12-01) 2.12-81 looked for
  `arm64-efi/chain.mod` at `insmod chain` and answered `chainloader` with `can't find command`; 2.12-83 read no
  file and ran the command.
- The copied module serves 2.12-81 and loads only with Secure Boot off (`docs/secure-boot.md`).
- From 4.9 the generator runs without GRUB's script library, whose catalogs do not hold its one message. On the
  device grub2-mkconfig wrote `grub.cfg` with it byte for byte as with 4.8's (2026-12-02).

## Bluetooth pairings shared with Windows

- Windows' LE bonds: `HKLM\SYSTEM\CurrentControlSet\Services\BTHPORT\Parameters\Keys\<adapter>\<device>` holds
  `LTK` (16 B), `KeyLength`, `ERand` (QWORD, little-endian; BlueZ `Rand` in decimal), `EDIV`, `IRK`, `AddressType`
  (1 = random) and `AuthReq` (0x04 MITM). `Keys` is SYSTEM-only; `reg save` of its parent `Parameters` works
  elevated.
- BlueZ `info` fields: `[LongTermKey] Key/Authenticated/EncSize/EDiv/Rand` (`Authenticated` is the MGMT LTK type:
  0 legacy, 1 legacy+MITM, 2 SC, 3 SC+MITM), `[IdentityResolvingKey] Key`, `[General] AddressType=static|public`.
  Windows' `AuthReq` is only the requested value (the keyboard shows SC yet non-zero EDIV/Rand): Secure Connections
  is decided from `EDIV == ERand == 0`, MITM from AuthReq bit 0x04.
- Tools: `scripts/70-export-bt-pairings.sh` (WSL, one UAC prompt; always afresh, a re-pairing rewrites the keys)
  writes `build/out/sp11-bt-pairings.tar.gz`; `scripts/bt-pairings-from-hive.py` converts (python3-hivex, LE only,
  `BT_PAIRING_USB_IDS`); `/usr/libexec/sp11/sp11-bt-import-pairings`, also inside the tarball, imports.
- Windows keeps a device's USB VID/PID on its HID children (`VID&02045E_PID&0C7A`); the export merges them by the
  device's address. BlueZ reads the `info` files only at its start and watches none, so the import stops it while
  it replaces them.
- Both devices: legacy pairing, authenticated, static addresses; keyboard 045E:0C7A, pen 045E:0C0F; both connect
  without pairing again (`docs/verified.md`).
