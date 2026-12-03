# What the scripts decide for you

The choices built into the pipeline and the support RPM, with the reason for each. The mechanism behind every
bullet is in the working note it names.

- Kernel: Fedora's `kernel-7.3.6-300.fc45` source RPM with Fedora's configuration, rebuilt with the 118 patches of
  the branch `sp11/7.3.6` of the project's kernel fork, the submodule `linux-sp11` (on the stable tag `v7.3.6`,
  pinned by commit; SP11 revision 2 of 7.3.6) and with `payload/kernel-local`. [`docs/kernel.md`](../kernel.md);
  each patch, its authors and what it is needed for: [`docs/kernel-patches.md`](../kernel-patches.md).
  - `kernel-local` enables the patch set's touch driver, two camera sensor drivers and TPM driver (built in, so
    the TPM is there before the initramfs runs), and one driver Fedora's
    configuration leaves out, the video clock controller: without it Linux never lowers the power-rail and bus
    votes it takes at boot, and the compute DSP never wakes from sleep. The crypto engine, the other such device
    up to kernel 7.2, has its device-tree node disabled since 7.3 marks its driver broken.
  - The patches are ooaklee's Surface Pro 11 work from linux_ms_dev_kit-sp11 v23 with the X1E fixes from jglathe's
    tree that act on this machine, turbineBMW's camera branch, three changes from mainline 7.3 for deep sleep, five
    Adreno fixes, a Type-C fix and the DisplayPort HDR series carried from their postings, and this repository's
    own commits; that tree's Ubuntu packaging, SAUCE patches, camera stack and ADSP attach series are not
    carried.
  - Deep sleep takes the PCIe links down, so the memory reaches its low-power mode (about 0.33 W asleep instead of
    0.85 W). The modem loses power with its link and starts again after each wake; keeping its link up would keep
    the memory awake ([`docs/sleep.md`](../sleep.md)).
- HDR: GNOME offers its HDR switch only when the kernel exposes the colour-space and HDR-metadata properties and
  the panel's EDID announces HDR. The kernel's part is the DisplayPort HDR series in the patch set. The EDID's
  part sits in a DisplayID 2.0 extension that Fedora's `libdisplay-info` 0.3.0 does not read, so step 47
  rebuilds Fedora's own package with the upstream commits that do. The rebuild keeps the library's name and
  version, replaces Fedora's build in place, and any later Fedora build replaces it in turn.
  [`docs/display.md`](../display.md).
- Device tree: `qcom/x1e80100-microsoft-denali-oled.dtb` from the kernel package, on the 5G SKU
  `qcom/x1e80100-microsoft-denali-oled-5g.dtb`, the same tree with the modem on PCIe 5 (selected by the package
  `sp11-surface-modem`), and on the LCD model `qcom/x1p64100-microsoft-denali.dtb` (selected by
  `sp11-surface-lcd`). The ISO build chooses by the chip and the panel, as the LCD model reports the non-5G OLED
  model's SKU, then by the SKU ([`docs/lcd.md`](../lcd.md)).
  It is loaded explicitly everywhere: GRUB `devicetree` on the live media, `GRUB_DEVICETREE` in every boot entry
  through the kernel-install plugin `15-sp11-surface.install`, because Fedora's automatic selection
  (`kernel-uki-dtbloader`) matches none of this SKU's SMBIOS hardware IDs. [`docs/hardware.md`](../hardware.md),
  [`docs/fedora-media.md`](../fedora-media.md).
- Kernel arguments: `clk_ignore_unused pd_ignore_unused systemd.tpm2_wait=0`, which Fedora's "Snapdragon WoA
  Laptop Install" page prescribes for X1E laptops, and `soundwire_qcom.sp11_feedback_active_offset2_zero=1` (the
  SP11 audio patches). The live media adds nothing: with kernel 7.3.5 USB-C carries no data until the audio DSP's
  driver runs, so the live initramfs starts the DSP before it looks for the stick, as the installed system's does.
  Media up to 2026-11-23 kept the DSP off with `modprobe.blacklist=qcom_q6v5_pas rd.driver.blacklist=qcom_q6v5_pas`,
  the same page's advice for booting from USB-C. [`docs/hardware.md`](../hardware.md), The DSP on the live media.
- GRUB: `gfxterm` at the panel's native `2880x1920,auto` with a DejaVu Sans Mono PF2 font of size 32 (150x50
  characters), built with `grub2-mkfont` to fit GRUB's character cell and shipped in the support RPM
  (`/usr/share/sp11/fonts/sp11-console.pf2`, named by `GRUB_FONT`), since GRUB has no text-scale setting and sizes
  its character cell from the loaded font. The live menu is Fedora's own with the device tree and the kernel
  arguments added to each entry. Installed menu order: Fedora entries, Windows Boot Manager, UEFI Firmware Settings.
  [`docs/fedora-media.md`](../fedora-media.md).
- Windows dual-boot: `/etc/grub.d/29_sp11_windows` finds the ESP holding `EFI/Microsoft/Boot/bootmgfw.efi` (a
  separate Windows ESP is fine) and adds a chainload entry, `--unrestricted` as Fedora's own (with a GRUB password
  Windows still starts without it), which the Secure Boot menu copies. The support RPM switches os-prober off: from
  1.81-13, an update newer than the live image, it finds Windows on aarch64 as well and would add a second entry of
  the same name, without `--unrestricted` ([`docs/fedora-media.md`](../fedora-media.md)). The `chainloader`
  command is built into Fedora's GRUB image from 2.12-82 on; a fresh installation has 2.12-81 until its first
  update, so the `chain` module is copied from `grub2-efi-aa64-modules` to `/boot/grub2/arm64-efi/`, loadable
  while Secure Boot is off. [`docs/hardware.md`](../hardware.md), Windows in GRUB.
- Secure Boot, optional: Fedora's own boot entries start no kernel on this firmware while Secure Boot is on,
  because shim's loader does not return: the firmware overwrites a field of shim's record of the image, and
  shim's measurement of the image then never ends. GRUB's `chainloader` does start an image, so each kernel
  gets one file signed with the owner's key (a boot stub, the kernel and the device tree), built by step 25 and
  packaged beside the kernel. The support RPM's `sp11-secureboot` copies it and the initramfs to the ESP and
  writes GRUB entries that the menu reads only while Secure Boot is on. The key never enters the repository or a
  package. [`docs/secure-boot.md`](../secure-boot.md), shim's loader.
- SELinux, sandboxes and CPU frequency: the kernel uses Fedora's configuration, so SELinux runs enforcing with
  Fedora's targeted policy and unprivileged user namespaces (Flatpak's bwrap, browser sandboxes) work as on any
  Fedora. Fedora builds `scmi-cpufreq` as a module that does not load on its own on these laptops; the support RPM
  loads it (`/usr/lib/modules-load.d/sp11-scmi-cpufreq.conf`, Fedora's documented fix).
  [`docs/kernel.md`](../kernel.md).
- Bluetooth address: the controller enumerates without one. The support RPM's helper gives it the address Windows
  reports for the built-in radio, which the shared pairings depend on: it waits for the kernel's notice that the
  controller's setup has ended and sends the kernel's management command once. `sp11-bt-apply` derives that
  address on the device from a firmware variable, so the package carries no per-unit value.
  [`docs/hardware.md`](../hardware.md).
- Wi-Fi address: the chip reports a placeholder that changes at every start. A udev rule gives the interface the
  address Windows uses, derived on the device from the same firmware variable, and leaves Fedora's per-network
  addresses for the connections in place. [`docs/hardware.md`](../hardware.md), Wi-Fi address.
- Audio: Fedora's own topology (in `qcom-firmware`) with alsa-ucm-conf's Surface Pro 11 profile, which Fedora's
  `alsa-ucm` does not ship yet. The support RPM carries that profile with the amplifier gain held at mainline's
  limit: the topology has no speaker protection, and the SP11 kernel does not limit the gain itself. The speakers
  are quieter than with the protected setup of support 4.2 and earlier. That setup's correction filter for the
  speakers, which Fedora's topology lacks, runs in PipeWire, inside the speakers' sink.
  [`docs/hardware.md`](../hardware.md), Audio.
- Pen: `sp11-iptsd` links against Fedora's `spdlog`, `fmt` and `inih`; the ISO build installs whichever of them the
  live image lacks (`LIVE_EXTRA_PKGS`; Workstation lacks `spdlog`) and refuses RPMs with unmet dependencies.
  [`docs/fedora-media.md`](../fedora-media.md).
- Stock kernel: the ISO build replaces the live root's stock kernel packages with the SP11 build of the same
  packages, so the installer installs only the SP11 kernel. The support RPM's dnf repository override hides the
  stock ones (`kernel`, `kernel-core`, `kernel-modules*`, `kernel-uki-*`) in every configured repository, while
  SP11 kernel RPMs install from local files as they are ([`docs/guide/update.md`](update.md)).
  [`docs/fedora-media.md`](../fedora-media.md).
- Firmware: the support RPM's own helper copies it from Windows on the device while it is missing, so no package
  carries Windows' files. It needs ntfs-3g, curl, msitools and xz, where Fedora's `qcom-firmware-extract`, which did
  this from 4.0 to 4.10, takes 58 packages with rpm-build, dislocker and Ruby; the ISO build still runs that tool on
  the build host. Without Windows the helper downloads the package Microsoft's Download Center page names for the
  Surface Pro 11, as Microsoft deletes each release's file at the next one; the package's licence allows one copy on
  your device and no publication, so only the device, and the builder's host for their own ISO, download it. The
  support RPM links the DSPs' device-tree images to the names the Denali device tree requests. The LCD model's
  Windows has the purwa zap shader, which the hardware refuses, and no video firmware of its own: `sp11-surface-lcd`
  links Qualcomm's 8380 files from Fedora's `qcom-firmware` instead. [`docs/hardware.md`](../hardware.md),
  [`docs/lcd.md`](../lcd.md).
- Initramfs: the DSP firmware and the Adreno microcode go into every initramfs, the live one included, so that
  the DSP starts before the root is looked for; the ISO carries the firmware package step 32 builds. No rescue
  image: Fedora's rescue entry would name a device-tree directory that does not exist. On the LCD model the panel's
  backlight drivers go in as well, or the panel stays dark until the root is mounted, the passphrase prompt
  included. [`docs/fedora-media.md`](../fedora-media.md).
- Live image: repacked as LZMA EROFS with the source image's file times (`mkfs.erofs --mkfs-time`), because `-T`
  alone stamps every file with the build time, which the installer then copies onto the installed system.
  [`docs/fedora-media.md`](../fedora-media.md).
- Sensors: the four RPMs of the stack are installed into the live root with their scriptlet effects applied by the
  build, and the installed system starts them on its first boot. [`docs/sensors.md`](../sensors.md).
- Tablet mode: mainline gives the Surface Pro 11 the Surface Aggregator's KIP cover switch, whose change event this
  firmware never sends, so the kernel always reported laptop mode. The SP11 patch set registers the POS posture
  switch instead, which follows the keyboard: tablet mode while it is detached or folded back. GNOME then offers
  auto-rotation (with the sensors packages), and libinput switches the keyboard and touchpad off while the
  keyboard is folded back. [`docs/tablet-mode.md`](../tablet-mode.md).
- Cameras: the drivers and device-tree nodes are part of the SP11 patch set; libcamera is Fedora's own package,
  unmodified. [`docs/camera.md`](../camera.md).
- GPS (5G SKU): the modem's location service answers over QRTR once a client registers the way Qualcomm's own
  client does, which libqmi and ModemManager do not, and its firmware sends no NMEA. The support RPM's
  `sp11-gnss` therefore speaks the service itself and writes each fix as NMEA to a socket GeoClue reads, only while
  an application asks for the exact location; across a sleep it pauses rather than closes, since GeoClue does not
  reconnect. [`docs/gnss.md`](../gnss.md).
- Modem (5G SKU): a udev rule keeps ModemManager off the modem's QMI port, which never answers and would block
  every suspend. The modem frames its data as MBIM, so from kernel revision 8 its data channels go to the kernel's
  MBIM driver; ModemManager and NetworkManager do the rest. From kernel revision 9 the modem keeps its power
  through a sleep, and a drop-in (support 3.9) makes ModemManager keep the modem across it instead of probing it
  again, so mobile data is back 2 s after a wake. These files and the selection of the device tree are a package
  of their own, `sp11-surface-modem`, so that `sp11-surface-support` is the same for every SKU: neither rpm nor
  Fedora's dnf can make a package's files or dependencies depend on the hardware. It requires the support RPM,
  so the model with 5G installs both by asking for it alone. [`docs/modem.md`](../modem.md).
- Hardware detection uses the built-in panel (WMI connection type internal) and the built-in Bluetooth radio, so an
  external monitor or a USB Bluetooth dongle does not change the result. [`docs/hardware.md`](../hardware.md).
