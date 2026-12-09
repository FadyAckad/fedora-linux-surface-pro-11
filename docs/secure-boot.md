# Secure Boot
The installed system with Secure Boot on: why Fedora's own boot path starts no kernel on this firmware, the route
that does, the stub, the signed boot image and its package, what the support RPM's tool keeps on the device,
GRUB's behaviour under Secure Boot, what it protects, known issues. The build steps and their pins:
`docs/pipeline.md`; GRUB, its font and the boot entries: `docs/fedora-media.md`; the TPM and the Windows entry:
`docs/hardware.md`; the procedure for a user: `docs/guide/secure-boot.md`.

## The route

- With Secure Boot on the Surface starts Fedora through the firmware, Fedora's signed shim, Fedora's signed GRUB,
  GRUB's `chainloader` and one file per kernel signed with the owner's key (a stub, the kernel and the unit's
  device tree); the kernel runs in lockdown `integrity`. On the device with shim-aa64 16.1-7, grub2-efi-aa64
  2.12-83 and kernel 7.3.5 revision 1: a test image on 2026-11-20, the packages on 2026-11-21.
- Fedora's own entries start no kernel with Secure Boot on. GRUB's `linux` command hands the image to shim's
  loader, and shim 16.1-7's `LoadImage()` does not return on this firmware (shim's loader). The screen stays as
  it is.
- `chainloader` is built into Fedora's arm64 GRUB from 2.12-82 on. 2.12-81, which a fresh installation has until
  its first GRUB update, lacks the command (`docs/hardware.md`, Windows in GRUB), and under Secure Boot GRUB
  loads no module file: the route needs the updated GRUB and was confirmed with 2.12-83.
- With Secure Boot on GRUB loads the image itself: it has shim verify the file, copies it and jumps into it. shim
  reports no memory attribute protocol and an executable heap on this firmware, and the jump works. With Secure
  Boot off the same command uses the firmware's loader.
- The owner's certificate must be in shim's key list (`mokutil --import`, confirmed in shim's key manager at the
  next start; enrolled on the tested unit on 2026-11-20). Without it GRUB answers `bad shim signature` and waits
  for a key (QEMU).
- The kernel's command line is the `chainloader` line's arguments, and the initramfs is a file on the ESP.
  Neither is signed, as in Fedora's own Secure Boot setup.

## shim's loader

- shim 16.1 answers `LoadImage()` itself. For an image in memory it registers its record of the image with the
  firmware (`InstallMultipleProtocolInterfaces`) and then checks, hashes and measures the image.
- Inside that call the firmware writes the address of code of its own core into one word of shim's record: the
  loaded image's `FilePath`, at offset 0x20. It does so when the word at 0x18, `DeviceHandle`, is zero, which it
  is whenever the caller's device path leads to no device: GRUB's memory-mapped path, or none. No other word
  changes (device, 2026-11-25).
- For the measurement shim's `tpm_log_pe()` calls `DevicePathSize()` on that field. The walk takes the core's
  code for path nodes and reaches one of length 0 after 70429 bytes, where it never advances: no firmware call
  and no error, while timers keep running. The interrupted program counter lay in that loop at 6 s and at 14 s
  (device, 2026-11-25).
- A test program that wrote shim's own value back after the registration call made the same `LoadImage()` call
  return `Success`, without a path and with GRUB's memory-mapped path; without the write GRUB's form stopped in
  the same start (device, 2026-11-25).
- From inside the call the firmware reports failed checks of its core, as hardware error records its variable
  service refuses: the DXE core's module GUID, the status code for an illegal software state, and the place
  `Image`, line 972. In the public DXE core the record of an image has a started flag at 0x18 and the entry
  point at 0x20, and its lookup yields a foreign pointer unchanged when the signature check fails without
  halting. On shim's record those two are `DeviceHandle` and `FilePath`. The vendor's routine is not public.
- shim's unload frees its record and leaves the protocols on the handle. The firmware wrote the same word into
  such a freed block at the next registration (device, 2026-11-25).
- A call whose device path names the file keeps the field, `DeviceHandle` being set: shim reads the file itself
  and returns. GRUB's `chainloader` and the patched stub do not call `LoadImage()` at all: a program started
  through `chainloader` runs on GRUB's own image handle (device, 2026-11-25).
- The firmware update of 2026-11-25 changed none of it: the same test gave the same result.
- No local fix (owner, 2026-11-25): Secure Boot works through the route above. A shim of our own as a second
  stage would only spare the stub its loader; Fedora's own entries would still lack the device tree, because
  GRUB's `devicetree` is a lockdown command.

## The stub

- systemd-stub 262.1 from Fedora 45's systemd source RPM (pinned in `sp11.conf`) with one patch
  (`payload/secureboot/stub/`), built alone in mock from `rpm/sp11-secureboot-stub.spec.in` in 20 s. It names
  itself `systemd-stub 262.1-sp11.1` in the EFI variable `StubInfo`. The stub is part of the signed file, so the
  installed systemd does not matter: a Fedora update of systemd asks for no rebuild.
- The patch starts the kernel without the firmware's `LoadImage()`, which shim's loader would answer, and reads
  the initramfs named by `sp11_initrd=<path>` from the ESP, the image's own volume first, in pieces of 1 MiB. It
  hands the file to the kernel through the interface GRUB uses for an initramfs.
- The stub reads the file because the kernel's own `initrd=` loader delivered none from the ESP on this
  firmware: the kernel panicked at the root mount (2026-11-20).
- A missing initramfs ends in two error lines for ten seconds and the return to GRUB; the kernel is not started
  (QEMU, 2026-11-21). `sp11_stub=debug` shows the stub's progress and pauses; `sp11_stub=shim-loader` takes
  systemd's own path.

## The signed image and its package

- Step 25 packs the stub, `vmlinuz` and the unit's device tree out of the built `kernel-core` RPM with `ukify`
  and signs the file with `sbsign`. The image has no `.cmdline` section, so the stub takes GRUB's arguments also
  with Secure Boot on, and no `.initrd`: the initramfs is the device's own, built there by dracut. It has no
  `.osrel` either, as the file names one kernel; `--hwids=""` keeps ukify from adding a hardware-ID table from the
  host's systemd, a choice among device trees that an image with one tree does not make. Its `.linux` and `.dtb`
  sections are byte for byte the package's files. It is 17.9 MB for 7.3.5 revision 1.
- Package `sp11-kernel-secureboot`: `/usr/lib/modules/<version>/sp11-secureboot.efi`, `.der` (the certificate) and
  `.info` (the kernel's checksum, the device tree, the stub, the certificate's checksum). It requires `kernel-core`
  of that version; `kernel-core-uname-r` would also be met by `kernel-uki-dtbloader`.
- From its release 2 one name serves every kernel, versioned like the kernel and followed by its own release
  (`7.3.6-300.sp11.1.2` for 7.3.6 revision 1) and install-only like a kernel module package
  (`installonlypkg(kernel-module)`): `dnf upgrade` installs a new kernel's image next to the older ones, also after
  the kernel, and dnf's limit of three kernels removes an image with its kernel (stand-in packages, dnf5 5.4.7,
  2026-11-25). Up to release 1 the name carried the kernel's version, and `dnf upgrade` never brought a new one;
  such a package stays until its kernel goes. On the device the install of 7.3.8 revision 1 by name removed the
  oldest kernel, 7.3.5 revision 4, and its release-1 image as a dependent package in the same transaction
  (2026-12-07).
- The key directory (`SECUREBOOT_KEY_DIR`, default `sp11-secureboot/` of the checkout: `sp11-mok.key`,
  `sp11-mok.crt`) is kept out of git by `.gitignore`, which also ignores `sp11-mok.key` anywhere in the tree. On the
  host only `sbsign` in step 25 reads the private key: it enters no mock root, no RPM and no file under `build/`.
  Without the directory step 25 builds nothing and step 26 has nothing to check.
- The kernel channel's signing job (`docs/pipeline.md`, Kernel channels) uses a copy: the key file, still encrypted,
  and its passphrase are secrets of the GitHub environment `kernel-signing`, which a job receives only once the
  maintainer approved its run; the job unlocks the key into `/dev/shm` for step 25 and shreds it at the step's end.
  The first image signed there (7.3.6 revision 1, 2026-11-29) started through shim on the device, and the TPM
  opened the root as under the images signed on the host: PCR 7 records the certificate that verified the image,
  and that is the same.
- The channel publishes the image in Copr projects of its own, apart from the kernel's (`docs/pipeline.md`, Kernel
  channels): it fits one certificate and the 5G model's device tree. The pipeline's step 12 takes that image only
  on a host whose step 25 would build from the same inputs, this certificate and device tree among them
  (`docs/pipeline.md`, Download step); on any other host step 25 signs one of its own.
- The private key is kept encrypted with its owner's passphrase (PKCS#8, scrypt). `sbsign` asks for the passphrase
  on the terminal; step 25 stops with a message when it has to sign without one, so a session without a terminal
  hands that step to the owner.
- A search for a leaked key must look for the private numbers: the modulus is in every signature and
  certificate.

## On the device

- `/usr/libexec/sp11/sp11-secureboot sync` keeps, for every installed kernel with a signed image, a boot entry and
  an initramfs, a copy of the image and of the initramfs in `/boot/efi/EFI/sp11sb` and writes
  `/boot/grub2/sp11-secureboot.cfg`. The copies have 8.3 names (`k` and seven hex digits of the version's checksum),
  which need no long-name support of the firmware's FAT driver, and are written under a temporary name, compared and
  renamed. Copies of kernels that are gone are deleted; files of another name are left alone.
- The entries file holds one `chainloader` entry per kernel, newest first, with the options of that kernel's own
  boot entry (`$tuned_params` passed on, the tool's own words dropped) plus `sp11_initrd=` for the entry's first
  initramfs file. The stub hands the kernel that one file: the second, tuned's `$tuned_initrd`, is empty, as no
  profile of tuned 2.28 in Fedora 45 adds an initramfs. GRUB's default names one of Fedora's entries, which match
  nothing there: GRUB then takes the first entry (`grub-core/normal/menu.c`), the newest signed kernel. What else
  the file holds acts with Secure Boot on (GRUB under Secure Boot, below).
- The tool offers an image only for the kernel build its record names: a rebuild under the same version carries
  other module keys. It refuses options GRUB would interpret.
- `sync` runs after every kernel install and removal (`96-sp11-secureboot.install`, behind dracut's 50, tuned's
  92 and Fedora's default-entry plugin 95; it never fails the install), in the scriptlets of the support RPM and
  of the add-on, and in `sp11-secureboot.service` at every start and shutdown. The support RPM's `%posttrans` runs
  it after `grub2-mkconfig`, which rewrites every entry's options: the signed entries take theirs from there. The
  unit carries over what changes outside kernel-install, an initramfs rebuilt by hand or an entry edited with
  `grubby`, and its journal holds what each run did.
- `grub.cfg` reads the entries file only when GRUB's variable `lockdown` is `y`, its state with Secure Boot on
  (`/etc/grub.d/09_sp11_secureboot`, before Fedora's `10_linux`; 08 is Fedora's `08_fallback_counting`). With
  Secure Boot off the menu and its default are Fedora's.
- `status` ends in one `RESULT:` line (`NOT SET UP`, `NOT READY`, `READY`, `ACTIVE`) and names every installed
  kernel without a signed image. `remove` deletes the copies, the entries and the menu. `pcr9 <version>` prints
  the PCR 9 value of a start through that kernel's entry and fails for a kernel without one (What it protects).
- The copies take the image's 17.9 MB and the initramfs, 79 MB on the tested unit, per kernel; its ESP had
  1864 MiB free with one kernel's copies (2026-11-21).
- Support 4.9 on the device (2026-12-02): the upgrade ran grub2-mkconfig and `sync` with the changed tools, and
  `grub.cfg`, the entries file, the menu's file and the theme's 21 files kept their checksums. `sync` by hand
  then answered `entries: /boot/grub2/sp11-secureboot.cfg unchanged` and `SYNC OK: 3 kernel(s) ready for Secure
  Boot`. At the next start the menu looked as before (owner) and a signed entry started.

## GRUB under Secure Boot

- GRUB refuses a font file from the disk (`prohibited by secure boot policy`, one error line before the menu)
  and draws the menu with its built-in font: small at the panel's native mode, the frame as question marks (QEMU and
  the device). The font inside Fedora's GRUB image, Unifont Regular 16, is as small.
- The entries file moves the text menu to the firmware's console (`terminal_output console`) while GRUB is locked
  down: it then has a drawn frame, in the firmware console's font, which is as small on this panel.
- Fedora's GRUB image has the theme engine and its PNG and JPEG readers built in, and a theme and its images
  load under Secure Boot; `videoinfo` is not built in. The PNG reader knows transparency only as an alpha
  channel.
- A graphical menu in the usual menu's look stands in front of that text menu. `sync` writes
  `/boot/grub2/sp11-secureboot-menu.cfg`: the signed entries, then the Windows entry and the
  firmware entry as `grub.cfg` holds them, each with a class `sp11-menu-N` before its own. It then has
  `sp11-secureboot-theme` draw the theme under `/boot/grub2/themes/sp11-secureboot`.
- The theme tool (Python's standard library) draws with the glyphs of the console font's PF2 file, which
  `sp11.env` names and which it does not check: the file is the package's own, checked by `grub-font-cell.py` when
  the package was built. It draws every entry's title as one PNG (`icons/sp11-menu-N.png`, all of one size, since
  a theme scales its icons to one), the frame from the glyphs GRUB's text menu draws it with (the heavy lines,
  U+250F and its kin), the menu's two help sentences and the countdown's. The titles GRUB draws itself get the
  colour `#00000000` and do not show. The frame, the help lines and the countdown are `#a8a8a8`, the light grey of
  GRUB's own menu.
- A title's first cell stays empty: the bar behind the highlighted entry begins one character before the text, as
  in the text menu. GRUB stretches the centre of a styled box to the entry's size, so a 4x4 image fills the bar.
  The frame is a styled box too: its corners are the font's own glyphs, each in its cell, and as GRUB stretches the
  sides to the frame's length, a side is only the line's profile, the glyph's middle column or row repeated.
- The theme's places are the text menu's. GRUB's graphical terminal leaves 10 pixels free at every side and
  lays the font's cells from the top left: 19x38 pixels, 150 columns and 50 rows at 2880x1920. The frame stands
  in column 1 and row 3 and in the last column but one and the last row but six, the help lines and the
  countdown in the rows below it. The screen's size is `SP11_GRUB_GFXMODE` of `sp11.env`. In QEMU at 2880x1920
  the frame, the highlighted entry's bar and the text lie on the same pixels in both menus (2026-11-22).
- The countdown is a progress bar tied to GRUB's timeout whose box carries the sentence as its left parts. It
  goes with the first key, as the text menu's line does.
- GRUB clears its terminal before it starts an entry. Under a theme the terminal is a window, by default 70 % of the
  screen in its middle, and only that turns black: Windows' boot manager left the rest of the menu on the screen
  (the device, 2026-11-22). The theme makes the window the whole screen (`terminal-left`, `terminal-top`,
  `terminal-width`, `terminal-height`, `terminal-border`), so no pixel of the menu is left once an entry is chosen.
- While GRUB is locked down the entries file loads `unicode`, sets the theme and reads the menu's file with
  `configfile`, as a menu of its own; `default`, `timeout` and `timeout_style` are exported for it. Without the
  file or the theme, or once that menu is left with Escape, the text menu on the firmware's console follows
  (QEMU, 2026-11-22).
- The menu stays a text menu, with a line from `sync` saying so, when the theme cannot be drawn (the tool or the
  font missing, the tool failing) or when an entry's title in `grub.cfg` is not one plain quoted word.
- A menu of its own is what gives every entry an image: a theme finds an entry's image by its class, and
  Fedora's firmware entry carries none.
- With Secure Boot on `grub.cfg` names no mode: its `gfxmode` line follows the font it cannot load. GRUB's video
  driver then takes the mode the display's EDID prefers, and 800x600 without one (its source; QEMU's displays
  have none). The device's menu is at 2880x1920 (owner, 2026-11-22). QEMU shows that size on a virtio display
  with the mode named in the VM's `grub.cfg`.
- `blscfg` lists Fedora's entries from the directory the variable `blsdir` names. While GRUB is locked down the
  entries file points it at `/grub2/fonts`, which holds none: the menu then lists the signed entries and what
  the other generators add (QEMU). Where `/boot` is no filesystem of its own that path does not exist and
  Fedora's entries stay listed.
- `insmod` of a module file prints nothing under Secure Boot (2.12-83), so no error line shows whether a module
  was loaded.
- Errors printed after `terminal_output gfxterm` do not reach a serial log; the signed entries switch to
  `console` first.
- A GRUB password works under Secure Boot: Fedora's signed image (2.12-81) has `password_pbkdf2` built in, and
  with `/boot/grub2/user.cfg` from `grub2-setpassword` Fedora's `01_users` block sets the superuser `root`. Pressing
  `e` then asked for `root` and the password (2026-11-23). Entries marked `--unrestricted` start without it: the
  signed entries, Fedora's own (`grub_arg --unrestricted` from `20-grub.install`) and the SP11 Windows entry
  (support 3.19), which started Windows without the password. UEFI Firmware Settings carries no `--unrestricted` and
  needs it; so did os-prober's Windows entry until support 3.20 switched os-prober off (`docs/fedora-media.md`).
- With the password, Escape from the graphical menu asks for `root` and the password, then the text menu follows
  (2026-11-23): GRUB 2.12 lets only an authenticated superuser leave a menu (`grub_show_menu` in
  `normal/menu.c`). A password it refuses brings the same menu back after a second, without a message (Fedora's
  GRUB 2.12-81 and 2.12-83 in QEMU).
- The graphical menu (`sp11-secureboot-menu.cfg`) copies only the blocks of `29_sp11_windows` and
  `30_uefi-firmware`; the text menu behind Escape is `grub.cfg`'s own, with whatever else `grub2-mkconfig` wrote.

## What it protects

- With Secure Boot on the firmware starts only signed boot loaders, GRUB only a signed image, and the kernel
  refuses unsigned modules and writes to its own memory. The only lockdown lines in the device's boots are
  hibernation's, which the unit does not use.
- Not protected: the initramfs and the command line, which are not signed, and the disk's content while the root
  is not encrypted. The tested installation's root is in LUKS2 with a key sealed in the TPM that opens it at the
  start, bound to PCR 7 from 2026-11-23 and to PCRs 7, 9 and 15 from 2026-12-05 (`docs/hardware.md`, TPM).
- A key bound to PCR 7 alone leaves the root to someone with the tablet. PCR 7 does not cover the command line or
  the initramfs, so GRUB's editor reaches a shell with the root open unless a GRUB password (`grub2-setpassword`)
  guards it and GRUB's command line. `/boot` and the ESP are not encrypted: from another system, or with the SSD
  taken out, they can replace the initramfs copy on the ESP, change the command line in
  `/boot/grub2/sp11-secureboot.cfg` or delete the GRUB password (`/boot/grub2/user.cfg`), and the signed start
  then opens the root with the TPM for their code.
- A partition with the root file system's UUID, which the boot entries show, needs no changed file: under
  `root=UUID=` the initramfs mounts it as the root, and the TPM still opens the real volume, which stays open after
  the switch. `sysroot.mount` waits only for `/dev/disk/by-uuid/...`; under `root=/dev/mapper/luks-<uuid>` it
  waits for the device only the unlock creates (systemd 262.1's generators on the host, 2026-12-05).
- `grub2-mkconfig`, which the support package runs at every upgrade, writes `root=` into every boot entry, and into
  `/etc/kernel/cmdline` when that is older than `/etc/default/grub`. `GRUB_DISABLE_LINUX_UUID=true` in
  `/etc/default/grub` makes it the device `grub2-probe` names, the `/dev/mapper` path for a btrfs root on a
  device-mapper device (GRUB 2.12-81's scripts and `grub2-probe` on the host, 2026-12-05).
- PCR 9 holds the command line and the initramfs (`docs/hardware.md`, Measured boot and the disk), and with them
  any file systemd-stub adds from the ESP: it hands the kernel one initrd. With `tpm2-measure-pcr=yes` in
  `crypttab` and the signed image's stub measuring the kernel, systemd-cryptsetup measures the volume key into
  PCR 15 at every unlock, a passphrase's included, and leaves its token plugins aside: a key that expects PCR 15
  at zero is refused once a volume was opened under the root's name (systemd 262.1's source).
- systemd-cryptsetup measures through systemd-pcrextend's socket, which Fedora 45's dracut 111 leaves out of the
  initramfs (its `systemd-pcrextend` module installs the program and `systemd-pcrphase-initrd.service` only): the
  measurement then fails (`Could not extend PCR`) and the volume opens all the same. An `install_items` line naming
  `systemd-pcrextend.socket`, `systemd-pcrextend@.service` and the socket's `sockets.target.wants` link adds them
  (images built on the host, 2026-12-05); from support 4.13 the package's `90-sp11.conf` carries it.
- The socket starts only on a measured start (`ConditionSecurity=measured-os`), and systemd-cryptsetup uses it only
  when `crypttab` names `tpm2-measure-pcr=` or `tpm2-measure-keyslot-nvpcr=` (systemd 262.1's source).
- On the device (systemd 262.2, 2026-12-05), with that line in a file in `/etc/dracut.conf.d/` and then in support
  4.13's file alone, systemd-pcrextend measured the root's key into PCR 15 in the initramfs as each unlock finished,
  a passphrase's too. The key bound to PCRs 7, 9 and 15 opened the root without a prompt in two starts of the entry
  it was enrolled in, and a start with an argument added in GRUB's editor got the passphrase prompt instead
  (`docs/hardware.md`, TPM).
- That key opens only starts of the entry it was enrolled in: each kernel's entry names its own initramfs on the
  command line, and a new kernel, an initramfs with other contents or another command line changes PCR 9. Kernel
  installs rebuild the initramfs; the packages do only at the first start after the installation, at the LCD
  package's first install, at an `sp11-sensors` upgrade from below 1.3 and when the firmware helper installs the
  DSP files. On the device the start after the helper's rebuild got the passphrase prompt, and the key enrolled
  again in it opened the next start (support 4.13, `docs/hardware.md`, TPM).
- dracut 111 builds reproducibly (`reproducible="yes"` in Fedora's `01-dist.conf`): two builds of one initramfs
  from unchanged files were the same byte for byte, two with `--no-reproducible` differed (the host, 2026-12-07).
- With unchanged PCR values `systemd-cryptenroll` reports
  `This PCR set is already enrolled, executing no operation.` and changes nothing. With no TPM key enrolled,
  `tpm2-device=` leads to the passphrase prompt:
  `No TPM2 metadata enrolled in LUKS2 header, falling back to traditional unlocking.` (systemd 262 against a
  software TPM, 2026-12-05).
- From support 4.14 `sp11-tpm-reenroll.service` enrolls the key again in a new kernel's first start, with Secure
  Boot on (`ConditionSecurity=uefi-secureboot`). It starts only while the mark `/var/lib/sp11/tpm-reenroll` exists
  (`ConditionPathExists=`); without it systemd skips the unit and logs
  `... skipped, unmet condition check ConditionPathExists=/var/lib/sp11/tpm-reenroll` (the device, 2026-12-09).
- The mark holds the PCR 9 value of a start through the new kernel's signed entry (`docs/hardware.md`, Measured
  boot and the disk). The kernel-install plugin `96-sp11-secureboot.install` writes it, on the encrypted root,
  after its sync, for each kernel the running system installs with its signed image, where `/etc/crypttab` names
  `tpm2-device=` outside a comment: on a root the TPM does not open, encrypted or not, the unit never starts.
- `sp11-secureboot pcr9 <version>` prints the value: from the entry's command line in `sp11-secureboot.cfg`
  without `$tuned_params`, the initramfs copy on the ESP and, where the running start has one, the stub's boot
  secret in `/run/systemd/stub/boot-secret` with the archive the stub packs it in (`docs/hardware.md`, Measured
  boot and the disk).
- In a start the passphrase opened, the unit compares the TPM's PCR 9 with the mark's value. Equal: it runs the
  enrolment command of `docs/guide/secure-boot.md`, 6, with that passphrase and removes the mark once the command
  succeeded. Not equal: it leaves the key and the mark, logs both values at priority `err` and ends as failed. A
  start the TPM opened leaves the mark, and so does a failed enrolment, which the next such start repeats.
- The value keeps changes made offline out of the key. The install takes it from what the encrypted root
  produced: Fedora's `20-grub.install` writes a new entry's options from `/etc/kernel/cmdline`, dracut builds the
  initramfs from the root. A command line or initramfs changed on `/boot` or the ESP afterwards gives another
  PCR 9, and the unit refuses; a later sync, which reads `/boot`, never writes the mark. An initramfs someone
  changed receives the passphrase itself when it is typed, with or without the unit.
- The key is enrolled by hand, as before, where no install wrote a mark: after an initramfs rebuilt outside a
  kernel install (the cases above), and for a signed image installed in a later transaction than its kernel,
  whose scriptlet only syncs. A rebuild or changed options between a kernel's install and its first start give
  another PCR 9 than the mark's: the unit refuses, and `kernel-install add` for that kernel writes the mark anew.
  So does a kernel installed in a start through Fedora's own entry, which has no boot secret.
- In step 26's chroot the install of a kernel with its image wrote the value a second computation gave for the
  entry's options and the initramfs copy; after a changed initramfs and a sync the tool printed another value and
  the mark kept the first; the plugin wrote none without `tpm2-device=` in `/etc/crypttab`, and in an overlay of
  the live root none for a kernel without a signed image (2026-12-09). With a boot secret in
  `/run/systemd/stub` the tool printed the value of the initramfs with the secret's archive.
- systemd-cryptsetup keeps the passphrases typed at its prompt, Plymouth's included, in root's user keyring as the
  user key `cryptsetup`, NUL-separated in the order typed, for 150 s (`password-cache=yes` by default). Only a
  possessor may read it: a service reaches it with `KeyringMode=shared`, which links root's user keyring into its
  session keyring, not with the default `private` (systemd 262.1's source and the host).
- `systemd-cryptenroll` takes the passphrase from `$PASSWORD` and refuses `--wipe-slot` without a device
  (`Wiping requested and no block device node specified, refusing.`). The unit passes the last passphrase typed,
  the one that opened the root, and the partition under `/var`'s mapping. Against a software TPM it enrolled the
  key in a free slot, wiped the old one and removed the mark, and the new key alone opened the volume. With
  another value in the mark, or none, it failed with its line and changed nothing; with a wrong passphrase or none
  cached the key and the mark stayed; without a TPM key in the header it removed the mark (systemd 262.1,
  2026-12-09).
- On the device (kernel 7.3.8 revision 1, systemd 262.2, 2026-12-09) the tool's value for the running kernel's
  entry was the TPM's PCR 9. After `kernel-install add` and an initramfs rebuilt behind it, the start got the
  passphrase prompt, PCR 9 was the value the tool had printed for the rebuilt entry, and the unit failed with its
  line, the key and the mark as before. After another `kernel-install add` the passphrase start enrolled the key
  in 2.7 s (key slot 2, slot 1 wiped, the mark removed), and the next start opened the root without a prompt.
  No SELinux denial.
- The initramfs's emergency shell asks for root's password, whose hash dracut copies into it, and opens none for
  a locked root, Fedora's default: dracut 111 runs `sulogin` without `-e` unless the command line names
  `SYSTEMD_SULOGIN_FORCE`.
- Whoever holds the signing key can sign an image the Surface accepts.

## Known issues

- The live medium needs Secure Boot off: its kernel goes through GRUB's `linux` command.
- A kernel without a signed image cannot be started while Secure Boot is on. GRUB starts the newest signed one
  instead, and `status` names the kernel without.
- A module the kernel's build did not sign is refused while Secure Boot is on.
- The route rests on Fedora's GRUB loading a `chainloader` image itself under Secure Boot and on this firmware
  letting that image run. If an update of shim or GRUB ends either, Fedora starts again with Secure Boot off.
- With Secure Boot on no font file can be loaded: the text menu behind the graphical one is small (the firmware
  console's font), and so are GRUB's editor and command line, which `e` and `c` open from the graphical menu in
  Unifont 16 across the whole screen (QEMU, 2026-11-22).
- A title longer than the menu's line is cut, as the text menu cuts it.
- QEMU cannot run the route to its end with Fedora's GRUB: its firmware with Secure Boot forbids executing the
  memory GRUB's loader uses. The host's checks to the kernel use a GRUB with one changed instruction. Its virtio
  display, which gives the panel's size, shows no firmware console: the text menu behind the graphical one shows
  on the serial line only.

## History

- 2026-11-20: six device rounds. shim's loader does not return on this firmware; the route through GRUB's
  `chainloader` and the patched stub starts Fedora with Secure Boot on.
- 2026-11-21: the route as packages (the stub, the signed image's add-on, support 3.12 with `sp11-secureboot`) and
  3.13's menu on the firmware's console, confirmed on the device.
- 2026-11-22: support 3.14 to 3.16, confirmed on the device: the graphical menu, drawn on the device in the usual
  menu's font and places, the whole screen cleared before an entry starts, and the route with less code (no `try`,
  no rules for GRUB's default, no sandbox tests; step 26 checks the installed packages).
- 2026-11-23: a GRUB password under Secure Boot, the Windows entry `--unrestricted` (support 3.19), and the
  encrypted root opened by a key sealed in the TPM against PCR 7; confirmed on the device.
- 2026-11-25: the cause of shim's loader not returning (shim's loader), from five trace rounds on the device;
  the same after a firmware update; left without a local fix.
- 2026-11-29: the first image signed by the kernel channel's job on GitHub, confirmed on the device.
- 2026-12-01: GRUB 2.12-81 found without the `chainloader` command (QEMU), against this note's earlier line; the
  tool without its test mode (support 4.8), which nothing had used since the sandbox tests went.
- 2026-12-02: support 4.8's tool on the device: the state lines 4.7's gave, before and after the upgrade, and a
  start through its entries. Support 4.9: the tool reads `sp11.env` as the other scripts do and asks once for the
  filesystem mounted at `/boot/efi`; the menu's tool without checks of a font the build has checked. On the
  device 4.9 left the entries, the menu and the theme byte for byte as 4.8 had written them. The image's own Copr
  projects, and the pipeline's download of an image this host's key signed.
- 2026-12-05: what the PCR 7 key leaves open to someone with the tablet, what PCRs 9 and 15 and a root named by its
  mapper device close, and what they need from GRUB and dracut. On the device the key bound to PCRs 7, 9 and 15
  opened the root, and a changed command line got the passphrase prompt. Support 4.13 carries the dracut line, which
  alone measured the unlock on the device; after the firmware helper's rebuild the key, enrolled again, opened the
  next start.
- 2026-12-07: 7.3.8 revision 1's image from the image's beta project; the install removed the oldest kernel's
  image with that kernel, and the key, enrolled again in the new kernel's first start, opened the next.
- 2026-12-09: support 4.14's unit, which enrolls the key again in a new kernel's first start by itself, and only
  where the start's PCR 9 is the value the kernel's install recorded: against a software TPM and in step 26;
  the tool's value against the TPM's PCR 9 in QEMU, with and without the stub's boot secret. On the device the
  unit refused the start after a rebuilt initramfs and enrolled the key once the kernel was added again.
