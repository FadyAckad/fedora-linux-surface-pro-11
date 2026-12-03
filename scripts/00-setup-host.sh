#!/usr/bin/bash
. "$(dirname "$0")/lib.sh"

[ "$(uname -m)" = aarch64 ] || die "this build must run on an aarch64 host (native mock builds of the kernel and the aarch64 RPMs)"
grep -q '^ID=fedora' /etc/os-release || die "this build expects a Fedora host (found: $(. /etc/os-release; echo "$PRETTY_NAME"))"
as_root true || die "sudo is required"

free_gib=$(( $(df -k --output=avail "$BUILD_DIR" | tail -n 1) / 1048576 ))
[ "$free_gib" -ge 80 ] || die "need at least 80 GiB free under $BUILD_DIR (have ${free_gib} GiB)"

PKGS=(
  gcc make openssl perl-interpreter python3 rsync zstd xz dtc kmod binutils gawk file diffutils findutils which
  util-linux patch
  rpm-build rpmdevtools
  bubblewrap msitools
  gcc-c++ cmake meson ninja-build pkgconf-pkg-config cli11-devel eigen3-devel fmt-devel spdlog-devel
  inih-devel guidelines-support-library-devel systemd-rpm-macros
  xorriso erofs-utils erofs-fuse dracut dracut-live cpio curl git dosfstools isomd5sum
  grub2-tools-extra dejavu-sans-mono-fonts
  python3-hivex hivex
  mock
  createrepo_c
  systemd-ukify sbsigntools
)
log "installing build dependencies"
as_root dnf install -y -q "${PKGS[@]}"

case " $(id -nG) " in
  *" mock "*) ;;
  *) as_root usermod -aG mock "$USER" \
       && warn "added $USER to the 'mock' group; it applies in a new WSL session (wsl.exe --shutdown, or newgrp mock). Until then mock runs through sudo." ;;
esac

FR="$WINDOWS_ROOT/Windows/System32/DriverStore/FileRepository"
[ -d "$FR" ] || warn "Windows DriverStore not found at $FR; the sensors build (scripts/45) will fail, and the firmware package (scripts/32) comes from Microsoft's driver package"
command -v powershell.exe >/dev/null 2>&1 || warn "powershell.exe not reachable; hardware detection (scripts/05) needs WSL interop with Windows"

log "host ready: $(nproc) CPUs, ${free_gib} GiB free, gcc $(gcc -dumpversion), rpm $(rpm --version | awk '{print $3}')"
