#!/usr/bin/bash
# Step 00: install build dependencies on the aarch64 Fedora (WSL) host and sanity-check the environment.
. "$(dirname "$0")/lib.sh"

[ "$(uname -m)" = aarch64 ] || die "this build must run on an aarch64 host (native mock builds of the kernel and the aarch64 RPMs)"
grep -q '^ID=fedora' /etc/os-release || die "this build expects a Fedora host (found: $(. /etc/os-release; echo "$PRETTY_NAME"))"
as_root true || die "sudo is required"

# The kernel's mock buildroot (/var/lib/mock, the same WSL disk) takes about 40 GiB on top of the ISO work tree.
# No awk before the install below: the stock Fedora WSL image has no gawk.
free_gib=$(( $(df -k --output=avail "$BUILD_DIR" | tail -n 1) / 1048576 ))
[ "$free_gib" -ge 80 ] || die "need at least 80 GiB free under $BUILD_DIR (have ${free_gib} GiB)"

PKGS=(
  # tools the steps use (the kernel itself is built in a mock buildroot, scripts/20)
  gcc make openssl perl-interpreter python3 rsync zstd xz dtc kmod binutils gawk file diffutils findutils which
  util-linux patch
  # RPM packaging
  rpm-build rpmdevtools
  # the firmware package (scripts/32): Fedora's qcom-firmware-extract in a sandbox; msiextract unpacks Microsoft's
  # driver package for it on a host without Windows
  bubblewrap msitools
  # iptsd build
  gcc-c++ cmake meson ninja-build pkgconf-pkg-config cli11-devel eigen3-devel fmt-devel spdlog-devel
  inih-devel guidelines-support-library-devel systemd-rpm-macros
  # ISO remaster (isomd5sum: the media check checksum Fedora's live menu relies on)
  xorriso erofs-utils erofs-fuse dracut dracut-live cpio curl git dosfstools isomd5sum
  # GRUB console font (grub2-mkfont; DejaVu Sans Mono is the source face)
  grub2-tools-extra dejavu-sans-mono-fonts
  # Windows Bluetooth pairing export
  python3-hivex hivex
  # builds in a buildroot of the target release: the kernel, sp11-iptsd (the target Fedora's fmt/spdlog)
  mock
  # sensors stack (scripts/45): `mock --chain` keeps a local repository between the builds
  createrepo_c
  # Secure Boot images (scripts/25, only with a signing key): ukify packs the file, sbsign signs it
  systemd-ukify sbsigntools
)
log "installing build dependencies"
as_root dnf install -y -q "${PKGS[@]}"

# mock refuses to build as an ordinary user outside the 'mock' group. Group changes only take effect in a
# new login session, so this is a warning, not a failure: lib.sh falls back to `sudo mock` meanwhile.
case " $(id -nG) " in
  *" mock "*) ;;
  *) as_root usermod -aG mock "$USER" \
       && warn "added $USER to the 'mock' group; it applies in a new WSL session (wsl.exe --shutdown, or newgrp mock). Until then mock runs through sudo." ;;
esac

FR="$WINDOWS_ROOT/Windows/System32/DriverStore/FileRepository"
[ -d "$FR" ] || warn "Windows DriverStore not found at $FR; the sensors build (scripts/45) will fail, and the firmware package (scripts/32) comes from Microsoft's driver package"
command -v powershell.exe >/dev/null 2>&1 || warn "powershell.exe not reachable; hardware detection (scripts/05) needs WSL interop with Windows"

log "host ready: $(nproc) CPUs, ${free_gib} GiB free, gcc $(gcc -dumpversion), rpm $(rpm --version | awk '{print $3}')"
