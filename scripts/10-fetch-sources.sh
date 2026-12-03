#!/usr/bin/bash
. "$(dirname "$0")/lib.sh"
require_cmd curl sha256sum git python3 tar xz cpio rpm2cpio dnf

if [ "${KERNEL_ONLY:-0}" != 1 ]; then
  submodule_pin hexagonrpc "$HEXAGONRPC_COMMIT"
  git_pin "$LIBSSC_REPO" "$LIBSSC_COMMIT" "$CACHE_DIR/libssc"
  fetch "$IIO_SENSOR_PROXY_SRPM_URL" "$CACHE_DIR/$IIO_SENSOR_PROXY_SRPM"
  verify_sha256 "$CACHE_DIR/$IIO_SENSOR_PROXY_SRPM" "$IIO_SENSOR_PROXY_SRPM_SHA256"
  fetch "$LIBDISPLAY_INFO_SRPM_URL" "$CACHE_DIR/$LIBDISPLAY_INFO_SRPM"
  verify_sha256 "$CACHE_DIR/$LIBDISPLAY_INFO_SRPM" "$LIBDISPLAY_INFO_SRPM_SHA256"
  fetch "$LIBDISPLAY_INFO_STOCK_URL" "$CACHE_DIR/$LIBDISPLAY_INFO_STOCK_RPM"
  verify_sha256 "$CACHE_DIR/$LIBDISPLAY_INFO_STOCK_RPM" "$LIBDISPLAY_INFO_STOCK_SHA256"
  if [ "${PACKAGES_ONLY:-0}" = 1 ]; then log "the packages channel's sources present under $CACHE_DIR"; exit 0; fi
fi

fetch "$KERNEL_SRPM_URL" "$CACHE_DIR/$KERNEL_SRPM"
verify_sha256 "$CACHE_DIR/$KERNEL_SRPM" "$KERNEL_SRPM_SHA256"
fetch "$KERNEL_STOCK_CORE_URL" "$CACHE_DIR/$KERNEL_STOCK_CORE_RPM"
verify_sha256 "$CACHE_DIR/$KERNEL_STOCK_CORE_RPM" "$KERNEL_STOCK_CORE_SHA256"
kernel_patch_pin
G="$KERNEL_PATCH_GIT"
if [ ! -e "$G/.git" ]; then
  log "initializing the submodule linux-sp11 (the kernel fork, shallow)"
  git -C "$SP11_ROOT" submodule init -q -- linux-sp11 || die "cannot register the submodule linux-sp11"
  url=$(git -C "$SP11_ROOT" config --get submodule.linux-sp11.url) || die "no URL registered for the submodule linux-sp11"
  mkdir -p "$G" && git init -q "$G" && git -C "$G" remote add origin "$url" || die "cannot initialize $G"
fi
depth=0
until git -C "$G" merge-base --is-ancestor "$KERNEL_PATCH_BASE_COMMIT" "$KERNEL_PATCH_COMMIT" 2>/dev/null; do
  depth=$((depth + 64)); [ "$depth" -le 1024 ] || die "$KERNEL_PATCH_BASE ($KERNEL_PATCH_BASE_COMMIT) is not an ancestor of ${KERNEL_PATCH_COMMIT:0:12} within 1024 commits"
  [ "$depth" -gt 64 ] || log "fetching the pinned fork commit ${KERNEL_PATCH_COMMIT:0:12} back to $KERNEL_PATCH_BASE"
  git -C "$G" fetch -q --no-tags --depth="$depth" origin "$KERNEL_PATCH_COMMIT" \
    || die "cannot fetch $KERNEL_PATCH_COMMIT from $(git -C "$G" remote get-url origin)"
done
head=$(git -C "$G" rev-parse -q --verify HEAD 2>/dev/null || true)
if [ -z "$head" ]; then
  git -C "$G" checkout -q --detach "$KERNEL_PATCH_COMMIT" || die "cannot check out $KERNEL_PATCH_COMMIT in $G"
  git -C "$SP11_ROOT" submodule absorbgitdirs -- linux-sp11 >/dev/null 2>&1 || warn "linux-sp11/.git stays a directory (git submodule absorbgitdirs failed)"
elif [ "$head" != "$KERNEL_PATCH_COMMIT" ]; then
  die "linux-sp11 is checked out at ${head:0:12}, the index pins ${KERNEL_PATCH_COMMIT:0:12}: 'git -C linux-sp11 checkout --detach ${KERNEL_PATCH_COMMIT:0:12}' follows the pin, 'git add linux-sp11' pins the checkout (a changed patch set needs a new KERNEL_SP11_REV)"
fi
git -C "$G" diff --quiet HEAD -- || die "linux-sp11 has uncommitted changes; the patch set is read from commits only"
n=$(git -C "$G" rev-list --count "$KERNEL_PATCH_BASE_COMMIT..$KERNEL_PATCH_COMMIT")
if [ ! -f "$KERNEL_PATCH_SERIES/.complete" ] || [ "${FORCE:-0}" = 1 ]; then
  rm -rf "$KERNEL_PATCH_SERIES"; mkdir -p "$KERNEL_PATCH_SERIES"
  git -C "$G" format-patch -q --no-signature --no-renames -o "$KERNEL_PATCH_SERIES" \
    "$KERNEL_PATCH_BASE_COMMIT..$KERNEL_PATCH_COMMIT" || die "format-patch of the SP11 patch set failed"
  [ "$(find "$KERNEL_PATCH_SERIES" -name '*.patch' | wc -l)" = "$n" ] || die "the SP11 series does not have $n patches"
  kernel_series_check || die "the SP11 series does not rebuild the tree of $KERNEL_PATCH_COMMIT"
  touch "$KERNEL_PATCH_SERIES/.complete"
fi
log "SP11 patch set: $n commits, $KERNEL_PATCH_BASE..${KERNEL_PATCH_COMMIT:0:12}$([ -f "$(git -C "$G" rev-parse --git-path shallow)" ] && echo ' (shallow)')"

fetch "$SECUREBOOT_STUB_SRPM_URL" "$CACHE_DIR/$SECUREBOOT_STUB_SRPM"
verify_sha256 "$CACHE_DIR/$SECUREBOOT_STUB_SRPM" "$SECUREBOOT_STUB_SRPM_SHA256"
if [ "${KERNEL_ONLY:-0}" = 1 ]; then log "kernel sources present under $CACHE_DIR"; exit 0; fi

fetch "$FEDORA_ISO_BASEURL/$FEDORA_CHECKSUM_NAME" "$CACHE_DIR/$FEDORA_CHECKSUM_NAME"
fetch "$FEDORA_ISO_BASEURL/$FEDORA_ISO_NAME" "$CACHE_DIR/$FEDORA_ISO_NAME"
( cd "$CACHE_DIR" && sha256sum -c --ignore-missing "$FEDORA_CHECKSUM_NAME" 2>/dev/null | grep -x "$FEDORA_ISO_NAME: OK" >/dev/null ) \
  || die "Fedora ISO failed checksum verification"
log "verified $FEDORA_ISO_NAME"

fetch "$AUDIO_TOPOLOGY_URL" "$CACHE_DIR/$AUDIO_TOPOLOGY_FILE"
verify_sha256 "$CACHE_DIR/$AUDIO_TOPOLOGY_FILE" "$AUDIO_TOPOLOGY_SHA256"

git_pin "$IPTSD_REPO" "$IPTSD_COMMIT" "$CACHE_DIR/iptsd"
git_pin "$OE_REPO" "$OE_COMMIT" "$CACHE_DIR/oe"

fetch "$QCOM_FIRMWARE_EXTRACT_RPM_URL" "$CACHE_DIR/$QCOM_FIRMWARE_EXTRACT_RPM"
verify_sha256 "$CACHE_DIR/$QCOM_FIRMWARE_EXTRACT_RPM" "$QCOM_FIRMWARE_EXTRACT_SHA256"

DEPS_DIR="$CACHE_DIR/rpm-deps/f$FEDORA_RELEASE"; mkdir -p "$DEPS_DIR"
for pkg in $LIVE_EXTRA_PKGS; do
  if [ "${FORCE:-0}" = 1 ] || ! ls "$DEPS_DIR/$pkg"-[0-9]*.rpm >/dev/null 2>&1; then
    log "downloading $pkg (Fedora $FEDORA_RELEASE)"
    rm -f "$DEPS_DIR/$pkg"-[0-9]*.rpm
    ( cd "$DEPS_DIR" && dnf -q download --releasever="$FEDORA_RELEASE" --arch=aarch64 "$pkg" ) || die "dnf download $pkg failed"
  fi
done
for pkg in $SENSORS_DEPS_PKGS; do
  if [ "${FORCE:-0}" = 1 ] || ! ls "$DEPS_DIR/$pkg"-[0-9]*.rpm >/dev/null 2>&1; then
    log "downloading $pkg (Fedora $FEDORA_RELEASE)"
    rm -f "$DEPS_DIR/$pkg"-[0-9]*.rpm
    ( cd "$DEPS_DIR" && dnf -q download --releasever="$FEDORA_RELEASE" --arch=aarch64 "$pkg" ) || die "dnf download $pkg failed"
  fi
done
log "all sources present under $CACHE_DIR"
