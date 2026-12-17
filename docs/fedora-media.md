# Fedora media
The source media and their layout, GRUB, the live initramfs and menu, Anaconda, kernel-install and BLS entries, the
live root repack, chroot and RPM pitfalls, and the Fedora 45 differences.

## Source media

- `FEDORA_TARGET` in `sp11.conf` picks the compose family: `ga` (`releases/<n>/`), `beta`
  (`releases/test/<n>_Beta/`) or `nightly` (`development/<n>/`, needs `FEDORA_COMPOSE=<stamp>`). `FEDORA_RELEASE`
  stays the numeric release (`--releasever`, `%{dist}`, cache keys); `FEDORA_MEDIA_VERSION` is the version string
  inside the ISO name (`45` for the release, `45_Beta` for the Beta). The default is the Fedora 45 release, compose
  1.4 (`Fedora-Workstation-Live-45-1.4.aarch64.iso`); the 45 Beta 1.3 stays under `releases/test/45_Beta/`.
- The CHECKSUM file name differs per family: GA `Fedora-Workstation-<v>-<c>-<arch>-CHECKSUM`, Beta
  `Fedora-Workstation-iso-<v>-<c>-<arch>-CHECKSUM`, nightly `Fedora-Workstation-iso-<n>-<arch>-<stamp>-CHECKSUM`;
  the body is the same clearsigned BSD digest, checked with `sha256sum -c --ignore-missing`.
- `FEDORA_EDITION` (default `Workstation`) names the desktop as in the ISO file name, `FEDORA_PRODUCT` the compose
  directory and CHECKSUM: KDE Plasma Desktop is edition `KDE-Desktop` but product `KDE` (`KDE/`,
  `Fedora-KDE-45-1.4-aarch64-CHECKSUM`); every other value is a spin under `Spins/`, which share the
  `Spins` CHECKSUM. `KDE-Mobile` is a spin.

## ISO layout

- `Fedora-Workstation-Live-45-1.4.aarch64.iso` (2.99 GB, volume id `Fedora-WS-Live-45`, composed 2026-10-28) is
  built by kiwi, as the 44 1.7 image was: the live root `/LiveOS/squashfs.img` is EROFS (LZMA, fragments, dedupe),
  1950 packages in 2.59 GB.
- Hybrid GPT + El Torito UEFI image + appended ESP. `/EFI/BOOT/grub.cfg` does
  `search --file --set=root /boot/<marker>` (`0xcdf4802f` in 45 1.4; it differs per compose), then
  `configfile ($root)/boot/grub2/grub.cfg`.
- Loader paths under `/boot/aarch64/loader/`: `linux`, `initrd`, the font `grub2/fonts/unicode.pf2`. Step 50 reads
  them from the ISO, maps `sp11-console.pf2` in beside the font and reproduces the layout with
  `xorriso ... -boot_image any replay -map ...`.
- The KDE Plasma Desktop image (`Fedora-KDE-Desktop-Live-45_Beta-1.3.aarch64.iso`, 3.4 GB, volume id
  `Fedora-KDE-Live-45`) has the same kiwi layout, loader paths and live menu, so step 50 remasters it unchanged.
  It carries Plasma 6.7.4, the same stock kernel set (7.2.0-61), Anaconda 45.22 with `slitherer` (Anaconda below)
  and every iptsd and sensors dependency, so step 50 installs no dependency RPM. KWin reads orientation and light
  over D-Bus itself (`net.hadess.SensorProxy`), so the SP11 iio-sensor-proxy satisfies its `Requires`.

## GRUB image, font and modules

- Fedora's aarch64 GRUB image lacks `efi_uga`, `video_bochs` and `video_cirrus`; the `chainloader` command is
  built in from 2.12-82 on, not in the 45 1.4 image's 2.12-81 (`docs/hardware.md`, Windows in GRUB).
  `insmod NAME` resolves `$prefix/arm64-efi/NAME.mod` and loads a module file with Secure Boot disabled only;
  `grub2-efi-aa64-modules` provides `/usr/lib/grub/arm64-efi/*.mod`.
- GRUB has no text-scale setting (`gfxterm` sizes its cell from the loaded PF2 font), so only a large font keeps
  the menu legible at the panel's native mode. Step 30 builds `sp11-console.pf2` with
  `grub2-mkfont -s "$GRUB_FONT_SIZE"` from DejaVu Sans Mono; at size 32 (pixels per em, support 3.10) the cell is
  19x38 px, 150x50 characters at 2880x1920: `gfxterm` keeps 10 pixels free at every side and lays the cells from
  the top left (the menu's frame measured in QEMU at that size, 2026-11-22). DejaVu's Bitstream-Vera licence
  needs the extra `License:` term and a font name without "Bitstream" or "Vera".
- `gfxterm`'s cell is as wide as the widest advance of the printable ASCII glyphs and as high as the font's tallest
  glyph (PF2 `MAXH`), with the baseline `ASCE` rows below its top, and rows a glyph draws outside its cell are lost.
  grub2-mkfont takes `ASCE` and `DESC` from the highest and lowest glyph of the whole face: at size 40 they were 42
  and 15 against a cell of 48, so the menu showed no underscore and cut every descender (support 3.9 on the device,
  2026-11-10). The support spec builds the font twice (step 30 itself up to 4.5), the second time with the `--asce`
  and `--desc` that `scripts/grub-font-cell.py` reads from the first, and refuses a font whose menu glyphs leave the
  cell.
- A PF2 file is a run of sections, each a 4-byte name, a 4-byte big-endian length and the body, `DATA` the last.
  `CHIX` holds 9 bytes per glyph (code point, flags, file offset); a glyph is its width, height, x offset, y offset
  (of its bottom row, from the baseline), advance and bitmap, the bits in one run across the rows.
  `grub-font-cell.py` and the Secure Boot theme tool read it so.
- GRUB's drawing can be checked on the host: the ISO's `grubaa64.efi` as `EFI/BOOT/BOOTAA64.EFI` beside a
  `grub.cfg` and the font on a `fat:` drive, under `qemu-system-aarch64 -M virt` with EDK2's `QEMU_EFI.fd` and
  `-device ramfb` (its GOP offers at most 1024x768; the host has no `virtio-gpu-pci`), a `usb-kbd` for `send-key`
  and QMP `screendump`. Both fonts drew there as on the device: size 40 with the fault, size 32 complete
  (2026-11-10).
- `00_header` honours `GRUB_FONT`: a single `if loadfont <path>` replaces its own font search, so exactly one font
  is loaded. The result (grub2 2.12-76.fc45; the same branch in 2.12-81, the 45 1.4 image's) is
  `if loadfont /grub2/fonts/sp11-console.pf2` and `set gfxmode=2880x1920,auto`. The font file must be under
  `/boot`: on the LUKS layout nothing else is readable by GRUB, 00_header's own fallback
  `/usr/share/grub/unicode.pf2` included.
- A `GRUB_FONT` naming a missing file makes 00_header run `grub2-probe` on it and grub2-mkconfig fails outright, so
  `sp11-grub-defaults` writes an empty `GRUB_FONT=` (the supported opt-out) whenever the copy into
  `/boot/grub2/fonts/` did not happen.
- The ESP stub `EFI/fedora/grub.cfg`, which Anaconda writes with `gen_grub_cfgstub`, does
  `search --fs-uuid <boot uuid>` and `configfile $prefix/grub.cfg` with `$prefix` set to `/boot/grub2`; it names
  one /boot, so a second Fedora on the same ESP takes the menu over.
- The Windows generator is `29_sp11_windows`, named to precede `30_uefi-firmware` (UEFI Firmware Settings) in
  `/etc/grub.d/` order. Its entry is the only Windows entry: `sp11-grub-defaults` sets `GRUB_DISABLE_OS_PROBER=true`
  (support 3.20), and `30_os-prober` then ends before it runs os-prober.
- `29_sp11_windows` mounts an unmounted ESP read-only to look for `bootmgfw.efi`, and its stdout is `grub.cfg`:
  `mount` writes some warnings to stdout. On GitHub's runner the host's ESP, mounted read-write outside the
  chroot's mount namespace, gave `mount warning:` and `* sda15: Can't mount, would change RO state`, whose
  apostrophe left the menu unparsable, so `grub2-mkconfig` failed, silently in the support RPM's `%posttrans`,
  and the previous menu stayed (2026-11-29). From support 3.25 the script discards `mount`'s output.
- With Fedora's own ESP beside Windows' (`docs/guide/install.md`, step 5) Windows' EFI partition stays unmounted,
  so the script mounts it at every menu rebuild; on the tested unit support 3.25's rebuilt menu carried the same
  Windows entries (2026-11-30).
- Fedora's aarch64 os-prober up to 1.81-12, the live image's, finds no Windows: its build sets no `ARCH` for
  aarch64, so the arm64 probes land in `os-probes/mounted/arm64/`, which os-prober never runs, and `mounted/efi/`
  holds only `05shell`. 1.81-13 (update FEDORA-2026-0e1a5d7a05, stable on 2026-11-22) sets `ARCH=arm64` and wrote a
  second `Windows Boot Manager (on …)` entry (`osprober-efi-…`), without `--unrestricted` (2026-11-23).

## Live initramfs and live menu

- The stock live initramfs is `dracut --no-hostonly --no-hostonly-cmdline` with `--install /.profile`,
  `--add "dmsquash-live livenet pollcdrom"` and `--omit multipath`; step 50 runs the same in a chroot of the live
  root, plus the omission below, with the support RPM's dracut drop-in active: the live initramfs starts the ADSP
  (`docs/hardware.md`, The DSP on the live media).
- Fedora's live `grub.cfg` is kept (`set default="1"` selects the media check, `timeout=10`). Step 50 changes only
  what the SP11 needs: the console-font block replaces `terminal_output console` after the
  `search --file --set=root <marker>` line, every `linux` line gets `$sp11_args` (the installed system's
  arguments) and loses Fedora's `quiet rhgb` (the boot messages tell a slow live boot from a frozen one; Anaconda
  gives the installed system its own `rhgb quiet`), and every `initrd` line a following `devicetree $sp11_dtb`; an
  unrecognised layout stops the build. The live menu's font is the support RPM's file, taken from the live root,
  so both menus are drawn with one font.
- `rd.live.check` needs the ISO checksum that `implantisomd5` writes and xorriso's remastering drops; step 50
  implants it again and checks the result with `checkisomd5`.

## Anaconda

- Anaconda (44.30 and 45.22) discovers kernels only from `/boot/vmlinuz-*` (45.22 also `vmlinuz-dtbloader.efi`)
  and runs `kernel-install add <ver> /lib/modules/<ver>/vmlinuz` for each. Step 50 installs the SP11 kernel with
  `--noscripts`, so it copies `vmlinuz` and `.vmlinuz.hmac` to `/boot` itself, as `20-grub.install` would.
- Only `preserved_arguments` (`clk_ignore_unused pd_ignore_unused arm64.nopauth`, in 45.22 and 45.30 also
  `systemd.tpm2_wait`) reach the boot args from the live command line, plus `rhgb quiet` and storage arguments;
  `modprobe.blacklist`, `rd.driver.blacklist`, the soundwire argument and the live root's `/etc/default/grub`
  never do. Anaconda's commands and their output are in `/var/log/anaconda/program.log`.
- The Web UI's "Share disk with other operating systems" partitions the free space automatically and reuses the
  first valid EFI System partition of the boot disk in name order (`schedule_partitions()` in
  `modules/storage/partitioning/automatic/utils.py`): on this unit Windows' 276 MB one, also when Fedora's own
  exists beside it. Run on a disk image with this unit's layout, Anaconda 45.30's storage code chose it whether
  Fedora's old EFI partition was deleted or kept (2026-11-23). "Encrypt my data" sits on the Storage
  configuration page, which the Web UI hides for "Mount point assignment" and "Reinstall Fedora" (that one keeps
  `/home`); "Use entire disk" removes Windows.
- Partitioned by hand (2026-11-23: Fedora's own 2 GB EFI partition, `/boot` ext4, `/` btrfs in LUKS2), Anaconda
  writes the `crypttab` line (`none discard,x-initrd.attach`) and `rd.luks.uuid=` into the boot entries, which the
  Secure Boot entries carry over (`docs/secure-boot.md`).

Installation order, from `modules/boss/installation.py`:

1. Payload: `PrepareSystemForInstallationTask` writes `/etc/modprobe.d/anaconda-denylist.conf` from
   `modprobe.blacklist=`; the live root is rsynced without `--delete`, excluding `/boot/loader/`.
2. Bootloader: `/etc/default/grub` is truncated with `GRUB_CMDLINE_LINUX` set to Anaconda's boot args,
   grub2-mkconfig creates `/etc/kernel/cmdline`, then `CreateBLSEntriesTask` deletes every BLS entry, runs
   `kernel-install add` and grub2-mkconfig again.
3. Configuration: `RecreateInitrdsTask` runs `dracut -f`.
4. On a BTRFS root (Fedora's default layout) `FixBTRFSBootloaderTask` repeats step 2 after step 3, so every
   entry's options and `/etc/kernel/cmdline` are rewritten from Anaconda's arguments after the kernel-install
   plugin ran; the `devicetree` line and the initramfs survive, the GRUB settings and the SP11-only arguments do
   not.

### The Web UI viewer

- `webui_web_engine` in `[User Interface]` is `firefox` in the `fedora` profile (Workstation's parent) and
  `slitherer` (QtWebView on Qt WebEngine) in `/etc/anaconda/profile.d/fedora-kde.conf` and the spins' profiles;
  `/usr/bin/anaconda` merges the defaults, the profile and `/etc/anaconda/conf.d/*.conf` into
  `/run/anaconda/anaconda.conf`, which `/usr/libexec/anaconda/webui-desktop` reads.
- On the device slitherer draws the installer corrupted (truncated text, the language list missing) while the
  Plasma desktop is fine. Its GPU rendering is the cause: `QTWEBENGINE_CHROMIUM_FLAGS=--disable-gpu` draws
  correctly, and KHelpCenter, widget-based on the same Qt WebEngine, draws correctly with the GPU, so nothing
  system-wide is changed. QtWebView versus Fedora's forced `QT_QPA_PLATFORM=xcb` (RHBZ 2483236) is not separated.
- Step 50 writes `/etc/anaconda/conf.d/90-sp11-webui.conf` (`webui_web_engine = firefox`) into any root that has
  `/usr/bin/slitherer` and stops when such a root has no Firefox (LXQt and SoaS in 45 Beta 1.3); Workstation has
  no slitherer. Step 60 checks that the resolved viewer is `firefox`; the `Failed to setup DBus connection` line
  its run logs is libblockdev, loaded with pyanaconda, finding no system bus in the chroot, not an error.

## kernel-install and BLS entries

- Fedora's `10_linux` (`update_bls_cmdline`) rewrites every BLS entry's `options` on each grub2-mkconfig from
  `root=… ro $GRUB_CMDLINE_LINUX $GRUB_CMDLINE_LINUX_DEFAULT`, and `/etc/kernel/cmdline` when it is missing or
  older than `/etc/default/grub`. `20-grub.install` takes a new entry's options from `/etc/kernel/cmdline`
  (running grub2-mkconfig first when that file is the older one), writes `devicetree /dtb-<ver>/$GRUB_DEVICETREE`
  and copies `/usr/lib/modules/<ver>/dtb` to `/boot/dtb-<ver>`.
- kernel-install resolves `layout=other` here ("Entry-token directory … not found"), so `90-loaderentry.install`
  quits and `/etc/kernel/devicetree` is never read.
- `15-sp11-surface.install` runs before `20-grub.install`: `sp11-grub-defaults` (the single writer of the
  `/etc/default/grub` policy, also run by `sp11-first-boot`, the support RPM's `%posttrans` and step 50), then the
  SP11 arguments appended to `/etc/kernel/cmdline` (now the newer file, so 20-grub does not rerun mkconfig).
- Up to support 4.7 the plugin also removed the Anaconda denylist of step 1, which media before support 3.18
  caused (`docs/hardware.md`, The DSP on the live media).
- Anaconda's last grub2-mkconfig still strips the SP11-only arguments (the soundwire argument; on 44 also
  `systemd.tpm2_wait=0`) and on BTRFS the GRUB settings, so the first boot runs without them; `sp11-first-boot`
  fixes both for the second boot with `grubby --update-kernel=ALL --args` (which also updates
  `GRUB_CMDLINE_LINUX` and `/etc/kernel/cmdline`), `sp11-grub-defaults` and grub2-mkconfig.
- `sp11-first-boot` also rebuilds the running kernel's initramfs with the support RPM's dracut policy: an
  installation from the SP11 media has it already, a system that got the package afterwards does not until a new
  kernel, or `sp11-firmware-extract` installing the firmware, rebuilds the initramfs.

## Live root repack

- `mkfs.erofs -Ededupe` is single-threaded in erofs-utils 1.9.4 (hours);
  `-Efragments -C1048576 --workers=N -zlzma,level=6` takes about 5 minutes and is only slightly larger. Use
  `--file-contexts` from the root's own SELinux policy.
- `mkfs.erofs -T` alone implies `--all-time`, so every file gets the build time and Anaconda's `rsync -t` copies
  that onto the installed system; step 50 passes `--mkfs-time` and asserts that `/usr/lib/os-release` keeps its
  time.

## Chroot and RPM pitfalls

- In a chroot without udev `lsblk` reports empty PARTTYPE/FSTYPE; use `blkid -c /dev/null -o device -t TYPE=vfat`
  and `blkid -p -s PART_ENTRY_TYPE -o value DEV`.
- `%systemd_postun_with_restart NAME@.service` on a template unit is a no-op (`systemctl try-restart` rejects a
  name without instance); restart `'NAME@*.service'` explicitly.
- dracut `install_items` applies to `--no-hostonly` builds too: the support RPM's drop-in brings the Denali
  firmware into the live initramfs as well, which starts the ADSP. Up to support 3.25 the files were the support
  RPM's own; from 4.0 they are the package Fedora's `qcom-firmware-extract` builds, which step 32 builds on the
  host with the same tool and step 50 installs into the live root, so an installation from the ISO has it.
- `rpm --noscripts` also skips triggers, so step 50 runs `sp11-ucm-apply` and, from support 4.7,
  `sp11-wifi-board` (the Wi-Fi board file from the live root's `atheros-firmware`) in the chroot itself; on a
  normal install
  the support RPM's `%triggerin -- alsa-ucm` and `%triggerin -- grub2-efi-aa64-modules` fire for its own
  installation too, and systemd's file triggers reload systemd and udev, so the spec needs no `%post`.
- Fedora 45's rpm requires a valid signature by default (`%_pkgverify_level all`, rpm 6.0.1-5, the Change
  "Enforcing signature checking by default"): `rpm -U` refuses an unsigned SP11 RPM (`does not verify: no
  signature`) and Fedora's own dependency RPM as long as the target root has not imported Fedora's key (`NOKEY`).
  The verification steps pass `--define '_pkgverify_level none'` to the live root's rpm; steps 50 and 60 pass
  `_pkgverify_level digest` to the Fedora 45 host's `rpm --root`: digests stay mandatory, a signature is verified
  when its key is known, an unknown key is a warning again.
- Never install RPMs into the live root with `--nodeps`: `sp11-iptsd` without `spdlog` (which Workstation Live
  lacks) fails udev's `check-device`, so no `sp11-iptsd@` unit starts. `LIVE_EXTRA_PKGS` in `sp11.conf` lists
  what step 10 downloads and step 50 installs first; step 50 refuses unmet dependencies (`rpm -U --test`) and
  step 60 checks that the shipped binaries load.

## Fedora 45 differences (verified 2026-09-16 against 45 Beta 1.3, 2026-11-03 against 45 1.4)

The 45 1.4 Workstation image carries Anaconda 45.30 with anaconda-webui 90 and Firefox 158 (no slitherer), dnf5
5.4.6, dracut 111, grub2 2.12-81, systemd 262, rpm 6.1, fmt 12.1 without spdlog, every `SENSORS_DEPS_PKGS`
capability (`protobuf-c` from `protobuf3-c`), the stock kernel set below at 7.2.11-300 and the aarch64 dracut
modules `devicetree-firmware` and `qcom-adsp`; its `os-release` says `VERSION_ID=45`, `RELEASE_TYPE=stable`.

### Building for the target release

- fmt 11.2.0 to 12.1.0 and spdlog 1.15.3 to 1.17.0 change the sonames `sp11-iptsd` links against, so a host-built
  RPM cannot install into an F45 root: `IPTSD_BUILD_MODE=auto` builds iptsd in `mock` for the target whenever
  `FEDORA_RELEASE` differs from `rpm -E %{fedora}`, as the kernel and the sensors chain always are. The support
  RPM holds no compiled file since 4.4 (up to 4.3 `sp11-bt-set-addr`, libc-only); from 4.6 step 30 rebuilds its
  source RPM in `mock` for the target as well, which gives it the target's font and tools.
- `mock_rebuild` in `lib.sh` passes `--no-bootstrap-image` (no podman) and leaves the isolation to mock. mock 6.9
  takes systemd-nspawn only where PID 1's command is named `systemd` (`nspawn_supported()`): WSL starts it as
  `/sbin/init`, so mock builds in a plain chroot there, and on an installed Fedora 45 it built hexagonrpc under
  nspawn (2026-12-16). The retry with `--isolation=simple` that the helpers had up to then repeated the same run
  on WSL.
- `rpm/sp11-iptsd.spec.in` needs `BuildRequires: cmake`, as meson finds Microsoft.GSL only through its CMake
  config.

### kernel-uki-dtbloader

- On aarch64 Fedora's images boot `kernel-uki-dtbloader` and carry no `kernel-core` (the 44 1.7, 45 Beta 1.3 and
  45 1.4 sets: `kernel`, `kernel-modules{,-core,-extra}`, `kernel-uki-dtbloader`): a systemd-stub UKI with
  `.dtbauto` device trees and a `.hwids` table from Fedora's `stubble` package, which `Conflicts:` with
  `kernel-core` of the same version. Its `%posttrans` runs `kernel-install add` on `vmlinuz-dtbloader.efi`,
  `20-grub.install` writes an ordinary BLS entry, and the stub replaces a DTB it did not choose with its own of the
  same compatible.
- The SP11 media install `kernel-core` instead (`KERNEL_PKGS`): this unit's SMBIOS hardware IDs match no stubble
  entry (`docs/hardware.md`), and Fedora documents `kernel-core` with `GRUB_DEVICETREE` as the manual path.
  `kernel-tools` and `kernel-tools-libs` track the kernel version too but own nothing in `/boot`.

### The dnf5 repository override

- The support RPM keeps stock kernels off installed systems with
  `/usr/share/dnf5/repos.override.d/90-sp11-kernel.repo`, a `[*]` section with
  `excludepkgs=kernel,kernel-core,…,kernel-uki-*` that dnf5 5.4 applies to configured repositories only, so a
  kernel RPM given as a file installs from `@commandline` (step 35 checks this). A global `[main] excludepkgs` in
  `libdnf5.conf.d` (support 1.6 to 2.7) also hides local RPMs of those names.
- dnf5 has no `--disableexcludes`; the override is `dnf --setopt=disable_excludes='*' ...`.
- From support 3.24 `91-sp11-kernel-copr.repo` gives the section `[copr:copr.fedorainfracloud.org:*:sp11-kernel*]`
  an empty `excludepkgs=`, so the SP11 kernel's Copr projects (`docs/pipeline.md`, Kernel channels) may offer the
  kernel packages: dnf5 5.4.7 applies the later file's value to the repositories the section names and 90's to every
  other one (`dnf --dump-repo-config`, host, 2026-11-25). On the device (2026-11-29) `dnf list` showed the beta
  project's `kernel-core` and image and no kernel of Fedora's repositories.
- dnf5 reads the override files of `/usr/share/dnf5/repos.override.d` and `/etc/dnf/repos.override.d` in name
  order; an `excludepkgs` there adds to what an earlier file set, an empty one clears the list. `sp11-sensors` 1.16
  adds `92-sp11-sensors.repo`: `[*]` with `excludepkgs=iio-sensor-proxy`, then
  `[copr:copr.fedorainfracloud.org:*:sp11-packages*]` with an empty one. In the live root with 1.16 (2026-12-02),
  Fedora's repositories exclude the kernel packages and `iio-sensor-proxy`, the kernel's Copr projects
  `iio-sensor-proxy`, the packages channel's nothing (`docs/pipeline.md`, Packages channel); a local
  `iio-sensor-proxy` RPM reinstalls, which 1.15's `[main]` exclusion refused (`filtered out by exclude
  filtering`). The device with 1.16 (2026-12-02) gave the same dumps for the main configuration, `updates` and the
  packages channel's beta project.

### Rescue image and initramfs content

- No rescue image (`dracut_rescue_image="no"` in the support RPM's drop-in): `51-dracut-rescue.install` copies the
  kernel's BLS entry with the version replaced, so `devicetree /dtb-<version>/…` becomes
  `/dtb-0-rescue-<machine-id>/…`, a directory nothing creates.
- `LIVE_DRACUT_OMIT` in step 50 omits `devicetree-firmware`, whose `--no-hostonly` path globs
  `$fw_dir/qcom/x1e80100/*/*/*.mbn|elf`, the Denali set the support RPM's drop-in installs anyway. `qcom-adsp`
  stays: it modprobes `qcom_q6v5_pas` from a pre-udev hook, before the live root is looked for (`docs/hardware.md`,
  The DSP on the live media).
- The installed initramfs needs the Adreno microcode for plymouth's GPU probe, or early boot logs
  `failed to load gen70500_sqe.fw` until switch-root: `payload/90-sp11.conf` installs `qcom/gen70500_sqe.fw.xz`
  and `qcom/gen70500_gmu.bin.xz` from `qcom-firmware`, a support RPM `Requires:` since 2.0. `msm` names the two
  files in no module metadata dracut reads (7.3.5 revision 4's `msm.ko` has no `firmware:` line).
- The drop-in's first line puts the DSP firmware under `updates/` into every initramfs, or the ADSP starts without
  it (no audio, no battery). On the device dracut's `devicetree-firmware` module copies the same files, by the
  `firmware-name` properties of the running device tree; the line serves the builds the module does not: the live
  initramfs, which step 50 builds without it, and a build on a host without the Denali tree (step 36).

### Stock kernel removal from the live root

- Step 50 erases the stock set (`KERNEL_STOCK_PKGS`) from the live root with `rpm -e --noscripts` before installing
  the SP11 build of the same packages, so the installer only ever sees the SP11 kernel; a stock kernel left
  installed without its `/boot` image breaks `dracut --regenerate-all` (dracut 111 falls back to
  `/boot/efi/<machine-id>/<ver>/initrd` and fails with `Can't write to ...`). The depmod outputs are `%ghost`, so
  nothing stays behind; step 50 refuses any other module tree.
- `/boot/loader/entries` is `0700 root`, so an unprivileged shell cannot expand a glob inside it: the BLS cleanup
  runs root-side (`as_root find ... -delete`); an unprivileged `rm -rf .../entries/*.conf` is a silent no-op, which
  once shipped the source media's stock and rescue entries.
