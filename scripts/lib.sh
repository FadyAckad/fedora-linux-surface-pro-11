#!/usr/bin/bash
# Shared helpers for the SP11 Fedora live-ISO build. Source this file; do not execute it.
set -Eeuo pipefail
umask 022
export LC_ALL=C.UTF-8

SP11_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../sp11.conf
. "$SP11_ROOT/sp11.conf"

BUILD_DIR="$SP11_ROOT/build"
CACHE_DIR="$BUILD_DIR/cache"
WORK_DIR="$BUILD_DIR/work"
RPM_DIR="$BUILD_DIR/rpms"
OUT_DIR="$BUILD_DIR/out"
HARDWARE_ENV="$BUILD_DIR/hardware.env"
PAYLOAD_DIR="$SP11_ROOT/payload"
# The ALSA UCM device matcher's expression (POSIX ERE, tested against
# "<board_vendor>-<product_family>-<board_name>"), read from the file the support RPM installs: steps 05 and 60
# check the unit and the root against it.
UCM_SP11_REGEX=$(sed -n 's/^[[:space:]]*Regex "\(.*\)"$/\1/p' "$PAYLOAD_DIR/sp11-ucm-matcher.conf")
SPEC_DIR="$SP11_ROOT/rpm"
# The SP11 patch set: the kernel fork, the submodule linux-sp11. The pinned head is the gitlink in the index (what a
# commit of this repository records), not whatever the submodule has checked out; step 10 fetches it, checks the
# checkout against it and writes the series. Empty outside a git checkout: kernel_patch_pin refuses then.
KERNEL_PATCH_GIT="$SP11_ROOT/linux-sp11"
KERNEL_PATCH_COMMIT=$(git -C "$SP11_ROOT" rev-parse -q --verify ':linux-sp11' 2>/dev/null || true)
KERNEL_PATCH_SERIES="$CACHE_DIR/kernel-patches/${KERNEL_PATCH_COMMIT:-unpinned}"
# The hexagonrpc fork, the submodule hexagonrpc, pinned the same way (HEXAGONRPC_COMMIT, read by sp11.conf).
HEXAGONRPC_GIT="$SP11_ROOT/hexagonrpc"
# Anaconda drop-in step 50 writes into a live root that has slitherer, so the installer opens in Firefox; step 60
# checks it.
ANACONDA_WEBUI_DROPIN="etc/anaconda/conf.d/90-sp11-webui.conf"
mkdir -p "$CACHE_DIR" "$WORK_DIR" "$RPM_DIR" "$OUT_DIR"

log()  { printf '\033[1;34m[sp11]\033[0m %s\n' "$*" >&2; }
warn() { printf '\033[1;33m[sp11] WARNING:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[sp11] ERROR:\033[0m %s\n' "$*" >&2; exit 1; }

require_cmd() {
  local c
  for c in "$@"; do
    command -v "$c" >/dev/null 2>&1 || die "missing command '$c' (run scripts/00-setup-host.sh)"
  done
}

as_root() { if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi; }

# fetch URL DEST — idempotent, resumable download.
# The partial file is kept as DEST.part between attempts and curl resumes into it (-C -). curl's own
# --retry restarts from byte zero, which never gets a multi-GB ISO through a mirror that drops the
# connection mid-transfer (curl error 18). Every caller verifies a checksum afterwards.
fetch() {
  local url=$1 dest=$2 try rc size=0 prev
  if [ -s "$dest" ]; then log "cached: $(basename "$dest")"; return 0; fi
  log "downloading $(basename "$dest")"
  for try in $(seq 1 10); do
    rc=0
    curl -fsSL --retry 3 --retry-delay 3 --retry-all-errors -C - -o "$dest.part" "$url" || rc=$?
    if [ "$rc" -eq 0 ]; then mv -f "$dest.part" "$dest"; return 0; fi
    prev=$size
    size=$(stat -c %s "$dest.part" 2>/dev/null || echo 0)
    # 33/36: the server refused the range because .part is already complete. Hand it to the caller's
    # checksum check rather than starting the whole transfer again.
    if [ "$rc" -eq 33 ] || [ "$rc" -eq 36 ]; then
      if [ "$size" -gt 0 ] && [ "$size" = "$prev" ]; then mv -f "$dest.part" "$dest"; return 0; fi
    fi
    warn "$(basename "$dest"): interrupted (curl $rc) at $size bytes, retry $try/10"
    sleep 5
  done
  die "download failed after 10 attempts: $url"
}

sha256_of() { sha256sum "$1" | cut -d' ' -f1; }

verify_sha256() {
  local f=$1 want=$2 have
  have=$(sha256_of "$f")
  [ "$have" = "$want" ] || die "SHA-256 mismatch for $f: got $have, want $want"
  log "verified $(basename "$f")"
}

# verify_in_sums SUMSFILE FILE — verify FILE against a sha256sum-style list (matched by basename).
verify_in_sums() {
  local sums=$1 f=$2 want
  want=$(awk -v n="$(basename "$f")" '($2==n || $2=="*"n){print $1}' "$sums" | head -1)
  [ -n "$want" ] || die "$(basename "$f") is not listed in $sums"
  verify_sha256 "$f" "$want"
}

# git_pin REPO COMMIT DIR — shallow checkout of one exact commit (idempotent).
git_pin() {
  local repo=$1 commit=$2 dir=$3
  if [ -d "$dir/.git" ] && [ "$(git -C "$dir" rev-parse HEAD 2>/dev/null)" = "$commit" ]; then
    log "cached: $(basename "$dir") @ ${commit:0:12}"; return 0
  fi
  rm -rf "$dir"; mkdir -p "$dir"
  git -C "$dir" init -q
  git -C "$dir" remote add origin "$repo"
  git -C "$dir" fetch -q --depth 1 origin "$commit"
  git -C "$dir" checkout -q FETCH_HEAD
  [ "$(git -C "$dir" rev-parse HEAD)" = "$commit" ] || die "checkout of $repo@$commit failed"
}

# submodule_pin NAME COMMIT — the submodule NAME (under the repository root) checked out at COMMIT, its gitlink in
# the index: an empty directory is registered and gets only that commit (a shallow fetch by commit id); a checkout
# at another commit or with uncommitted changes dies, since the pin is the index's, not the checkout's. .gitmodules
# sets update = none on these submodules, so the generic commands leave them to the step that calls this.
# linux-sp11 needs its history back to the base and has its own loop in step 10.
submodule_pin() {
  local name=$1 commit=$2 dir="$SP11_ROOT/$1" url head
  [ -n "$commit" ] || die "no pinned commit for $name: it is not a submodule in this checkout's index"
  if [ ! -e "$dir/.git" ]; then
    log "initializing the submodule $name (shallow)"
    git -C "$SP11_ROOT" submodule init -q -- "$name" || die "cannot register the submodule $name"
    url=$(git -C "$SP11_ROOT" config --get "submodule.$name.url") || die "no URL registered for the submodule $name"
    mkdir -p "$dir" && git init -q "$dir" && git -C "$dir" remote add origin "$url" || die "cannot initialize $dir"
  fi
  git -C "$dir" cat-file -e "$commit^{commit}" 2>/dev/null \
    || git -C "$dir" fetch -q --no-tags --depth=1 origin "$commit" \
    || die "cannot fetch $commit from $(git -C "$dir" remote get-url origin)"
  head=$(git -C "$dir" rev-parse -q --verify HEAD 2>/dev/null || true)
  if [ -z "$head" ]; then
    git -C "$dir" checkout -q --detach "$commit" || die "cannot check out $commit in $dir"
    # its .git into the superproject's, as `git submodule add` lays it out
    git -C "$SP11_ROOT" submodule absorbgitdirs -- "$name" >/dev/null 2>&1 || warn "$name/.git stays a directory (git submodule absorbgitdirs failed)"
  elif [ "$head" != "$commit" ]; then
    die "$name is checked out at ${head:0:12}, the index pins ${commit:0:12}: 'git -C $name checkout --detach ${commit:0:12}' follows the pin, 'git add $name' pins the checkout"
  fi
  git -C "$dir" diff --quiet HEAD -- || die "$name has uncommitted changes; the sources are read from the pinned commit only"
  log "$name @ ${commit:0:12}$([ -f "$(git -C "$dir" rev-parse --git-path shallow)" ] && echo ' (shallow)')"
}

# dtb_for_hardware CPU PANEL SKU — the unit's device tree (sp11.conf): the X1P64100 with an LG Display panel takes
# the LCD tree; the X1E80100 with a Samsung panel the 5G tree on the SKU with 5G, the OLED tree otherwise. The SKU
# alone cannot tell the non-5G OLED model from the LCD model, which report the same one. Returns 1 for any other
# pairing.
dtb_for_hardware() {
  if [[ $1 =~ $SP11_SOC_LCD_REGEX ]] && [ "$2" = "$SP11_PANEL_LCD" ]; then echo "$SP11_DTB_LCD"
  elif [[ $1 =~ $SP11_SOC_OLED_REGEX ]] && [ "$2" = "$SP11_PANEL_OLED" ]; then
    if [[ $3 =~ $SP11_SKU_5G_REGEX ]]; then echo "$SP11_DTB_5G"; else echo "$SP11_DTB_OLED"; fi
  else return 1; fi
}

load_hardware() {
  [ -f "$HARDWARE_ENV" ] || die "missing $HARDWARE_ENV (run scripts/05-detect-hardware.sh)"
  # shellcheck source=/dev/null
  . "$HARDWARE_ENV"
  # The device tree follows chip, panel and SKU (dtb_for_hardware). A hardware.env written before that choice
  # recorded the OLED tree for every SKU; one that holds only the SKU, as the kernel workflow's signing job writes
  # it, is an OLED unit's.
  local dtb cpu=${SP11_CPU:-X1E80100} panel=${SP11_PANEL_VENDOR:-SDC}
  dtb=$(dtb_for_hardware "$cpu" "$panel" "$SP11_SKU") \
    || die "unsupported hardware in $HARDWARE_ENV: SoC '$cpu' with panel '$panel'"
  if [ "${SP11_DTB_SELECTED:-}" != "$dtb" ]; then
    log "$HARDWARE_ENV selects ${SP11_DTB_SELECTED:-no device tree}; $cpu, $panel and $SP11_SKU take $dtb"
    SP11_DTB_SELECTED="$dtb"
  fi
  SP11_DTB="$dtb"
}

# render TEMPLATE DEST KEY=VALUE... — substitutes @KEY@ tokens, fails on leftovers.
render() {
  local src=$1 dest=$2; shift 2
  local content kv k v
  content=$(cat "$src")
  for kv in "$@"; do
    k=${kv%%=*}; v=${kv#*=}
    content=${content//"@$k@"/"$v"}
  done
  printf '%s\n' "$content" > "$dest"
  if grep -q '@[A-Z][A-Z0-9_]*@' "$dest"; then
    die "unrendered placeholder(s) in $dest: $(grep -o '@[A-Z][A-Z0-9_]*@' "$dest" | sort -u | tr '\n' ' ')"
  fi
}

# build_rpm SPEC_IN NAME SOURCEDIR [KEY=VALUE...] — renders the spec and builds one binary RPM into $RPM_DIR.
# Prints the resulting RPM path.
build_rpm() {
  local spec_in=$1 name=$2 sourcedir=$3; shift 3
  local top="$WORK_DIR/rpmbuild-$name"
  rm -rf "$top"; mkdir -p "$top"/{BUILD,BUILDROOT,RPMS,SPECS,SRPMS}
  render "$spec_in" "$top/SPECS/$name.spec" "$@"
  rm -f "$RPM_DIR/$name"-*.rpm
  rpmbuild -bb \
    --define "_topdir $top" --define "_sourcedir $sourcedir" --define "_rpmdir $RPM_DIR" \
    --define "_rpmfilename %%{NAME}-%%{VERSION}-%%{RELEASE}.%%{ARCH}.rpm" \
    --define "dist .fc${FEDORA_RELEASE}" \
    "$top/SPECS/$name.spec" >"$top/rpmbuild.log" 2>&1 \
    || { tail -40 "$top/rpmbuild.log" >&2; die "rpmbuild failed for $name (log: $top/rpmbuild.log)"; }
  ls -t "$RPM_DIR/$name"-*.rpm | head -1
}

# build_srpm SPEC_IN NAME SOURCEDIR [KEY=VALUE...] — renders the spec and builds one source RPM.
# Prints the resulting SRPM path. Used when the binary RPM has to be built elsewhere (see mock_rebuild).
build_srpm() {
  local spec_in=$1 name=$2 sourcedir=$3; shift 3
  local top="$WORK_DIR/rpmbuild-$name"
  rm -rf "$top"; mkdir -p "$top"/{BUILD,BUILDROOT,RPMS,SPECS,SRPMS}
  render "$spec_in" "$top/SPECS/$name.spec" "$@"
  rpmbuild -bs \
    --define "_topdir $top" --define "_sourcedir $sourcedir" --define "_srcrpmdir $top/SRPMS" \
    --define "dist .fc${FEDORA_RELEASE}" \
    "$top/SPECS/$name.spec" >"$top/rpmbuild-srpm.log" 2>&1 \
    || { tail -40 "$top/rpmbuild-srpm.log" >&2; die "rpmbuild -bs failed for $name (log: $top/rpmbuild-srpm.log)"; }
  local srpm; srpm=$(ls -t "$top/SRPMS/$name"-*.src.rpm 2>/dev/null | head -1 || true)
  [ -n "$srpm" ] || die "rpmbuild -bs produced no SRPM for $name"
  printf '%s\n' "$srpm"
}

# secureboot_stub_pins — the Secure Boot stub's inputs (docs/secure-boot.md): Fedora's systemd source RPM, pinned in
# sp11.conf, and the patches of payload/secureboot/stub/. Sets STUB_SRPM_IN, STUB_VERSION, STUB_TAG (what the stub
# reports), STUB_EXPECT (the package's version-release), STUB_PATCHES and STUB_INPUTS (recorded in the package).
secureboot_stub_pins() {
  STUB_SRPM_IN="$CACHE_DIR/$SECUREBOOT_STUB_SRPM"
  [ -s "$STUB_SRPM_IN" ] || die "missing $STUB_SRPM_IN (run scripts/10-fetch-sources.sh)"
  verify_sha256 "$STUB_SRPM_IN" "$SECUREBOOT_STUB_SRPM_SHA256"
  STUB_VERSION=$(rpm -qp --qf '%{VERSION}' "$STUB_SRPM_IN")
  STUB_TAG="$STUB_VERSION-sp11.$SECUREBOOT_STUB_RELEASE"
  STUB_EXPECT="$STUB_VERSION-$SECUREBOOT_STUB_RELEASE.fc$FEDORA_RELEASE"
  STUB_PATCHES="$PAYLOAD_DIR/secureboot/stub"
  ls "$STUB_PATCHES"/*.patch >/dev/null 2>&1 || die "no patch under $STUB_PATCHES"
  STUB_INPUTS=$(printf '%s\n' "SECUREBOOT_STUB_SRPM_SHA256=$SECUREBOOT_STUB_SRPM_SHA256" \
    | inputs_sha256 "$SPEC_DIR/sp11-secureboot-stub.spec.in" "$STUB_PATCHES")
}

# secureboot_stub_srpm — the stub's source RPM from the inputs secureboot_stub_pins set: the tarball out of Fedora's
# source RPM and the patches. Prints its path. Step 25 rebuilds it in mock, scripts/kernel-channel.sh hands it to Copr.
secureboot_stub_srpm() {
  local src="$WORK_DIR/secureboot-stub-src"
  rm -rf "$src"; mkdir -p "$src"
  ( cd "$src" && rpm2cpio "$STUB_SRPM_IN" | cpio -idm --quiet "./systemd-$STUB_VERSION.tar.gz" ) \
    || die "cannot unpack $SECUREBOOT_STUB_SRPM"
  [ -s "$src/systemd-$STUB_VERSION.tar.gz" ] || die "$SECUREBOOT_STUB_SRPM does not carry systemd-$STUB_VERSION.tar.gz"
  install -m 0644 "$STUB_PATCHES"/*.patch "$src/"      # applied by rpm/sp11-secureboot-stub.spec.in (%autosetup -p1)
  build_srpm "$SPEC_DIR/sp11-secureboot-stub.spec.in" sp11-secureboot-stub "$src" \
    VERSION="$STUB_VERSION" RELEASE="$SECUREBOOT_STUB_RELEASE" VERSION_TAG="$STUB_TAG" INPUTS="$STUB_INPUTS"
}

# secureboot_image_inputs KCORE CRT — what the signed boot image of the kernel package KCORE is built from, as its
# package records it: the stub's inputs (secureboot_stub_pins), the kernel package, the unit's device tree
# (load_hardware), the certificate CRT and the spec template. The signature is not part of it (sbsign records the
# signing time, so two builds of the same inputs differ there and nowhere else), and neither is the private key.
# Step 25 builds and checks by it; step 12 takes Copr's image only when it records the same.
secureboot_image_inputs() {
  printf '%s\n' "STUB_INPUTS=$STUB_INPUTS" "KERNEL_CORE_SHA256=$(sha256_of "$1")" "SP11_DTB=$SP11_DTB" \
    "CERT_SHA256=$(openssl x509 -in "$2" -outform DER | sha256sum | cut -d' ' -f1)" \
    | inputs_sha256 "$SPEC_DIR/sp11-kernel-secureboot.spec.in"
}

# mock_tail RESULTDIR — print the most informative log tail mock left behind.
mock_tail() {
  local f
  for f in "$1/build.log" "$1/mock-simple.out" "$1/mock.out"; do
    if [ -s "$f" ]; then tail -40 "$f" >&2; return 0; fi
  done
  return 0
}

# mock_rebuild SRPM NAME — rebuild SRPM in the $MOCK_CONFIG buildroot, move the binary RPM into $RPM_DIR
# and print its path. This is how a package links against the *target* release's libraries instead of the
# build host's: sp11-iptsd needs the fmt/spdlog sonames of the Fedora that the live media carries, and
# those change between releases (F44 libfmt.so.11/libspdlog.so.1.15, F45 libfmt.so.12/libspdlog.so.1.17).
mock_rebuild() {
  local srpm=$1 name=$2
  local cfg="/etc/mock/$MOCK_CONFIG.cfg"
  [ -f "$cfg" ] || die "no mock config $cfg (install mock-core-configs, or set MOCK_CONFIG)"
  local resultdir="$WORK_DIR/mock-$name"
  # A previous run under sudo leaves root-owned files here.
  as_root rm -rf "$resultdir"; mkdir -p "$resultdir"
  # mock refuses to build for a user outside the 'mock' group. 00-setup-host.sh adds the membership, but it
  # only takes effect in a new login session, so fall back to sudo in the session that ran the setup.
  local -a mock=(mock)
  case " $(id -nG) " in *" mock "*) ;; *) mock=(sudo mock) ;; esac
  # --no-bootstrap-image: build the bootstrap chroot with dnf rather than pulling
  # registry.fedoraproject.org/fedora:<n> through podman. dnf --releasever against the target repos is all
  # this needs, and it keeps the build off the container registry.
  local -a args=(-r "$MOCK_CONFIG" --resultdir="$resultdir" --no-bootstrap-image --rebuild "$srpm")
  log "rebuilding $(basename "$srpm") in the $MOCK_CONFIG buildroot (several minutes on the first run)"
  if ! "${mock[@]}" "${args[@]}" >"$resultdir/mock.out" 2>&1; then
    # nspawn is mock's default where systemd is pid 1; under WSL it can fail for reasons that have nothing
    # to do with the build, and the plain chroot backend works. Retry once before giving up.
    warn "mock failed with the default isolation; retrying with --isolation=simple"
    "${mock[@]}" --isolation=simple "${args[@]}" >"$resultdir/mock-simple.out" 2>&1 \
      || { mock_tail "$resultdir"; die "mock rebuild failed for $name (logs in $resultdir)"; }
  fi
  local built; built=$(ls -t "$resultdir/$name"-[0-9]*."$FEDORA_ARCH".rpm 2>/dev/null | head -1 || true)
  [ -n "$built" ] || { mock_tail "$resultdir"; die "mock produced no $name binary RPM (logs in $resultdir)"; }
  rm -f "$RPM_DIR/$name"-*.rpm
  install -m 0644 "$built" "$RPM_DIR/$(basename "$built")"
  printf '%s\n' "$RPM_DIR/$(basename "$built")"
}

# mock_rebuild_family SRPM ROOTNAME [MOCK_OPTION...] — rebuild SRPM in a buildroot of its own ($MOCK_CONFIG with
# --uniqueext=ROOTNAME, so a long build neither waits for nor blocks the shared root the other steps use), passing the
# options (--with/--without/--define) through, and copy every binary RPM it produced except the -debuginfo and
# -debugsource packages into $RPM_DIR, replacing older builds of the same names. Prints the copied paths. For source
# RPMs that build a package family (the kernel).
mock_rebuild_family() {
  local srpm=$1 root=$2; shift 2
  local cfg="/etc/mock/$MOCK_CONFIG.cfg"
  [ -f "$cfg" ] || die "no mock config $cfg (install mock-core-configs, or set MOCK_CONFIG)"
  local resultdir="$WORK_DIR/mock-$root"
  as_root rm -rf "$resultdir"; mkdir -p "$resultdir"
  local -a mock=(mock)
  case " $(id -nG) " in *" mock "*) ;; *) mock=(sudo mock) ;; esac
  local -a args=(-r "$MOCK_CONFIG" --uniqueext="$root" --resultdir="$resultdir" --no-bootstrap-image "$@" --rebuild "$srpm")
  log "rebuilding $(basename "$srpm") in the $MOCK_CONFIG buildroot ($root; log: $resultdir/build.log)"
  if ! "${mock[@]}" "${args[@]}" >"$resultdir/mock.out" 2>&1; then
    # Retry with the plain chroot backend only when mock itself failed before the build started (nspawn under WSL);
    # a failed rpmbuild leaves build.log behind and would only fail the same way again, after as long.
    if [ -s "$resultdir/build.log" ]; then mock_tail "$resultdir"; die "mock rebuild failed for $(basename "$srpm") (logs in $resultdir)"; fi
    warn "mock failed before the build started; retrying with --isolation=simple"
    "${mock[@]}" --isolation=simple "${args[@]}" >"$resultdir/mock-simple.out" 2>&1 \
      || { mock_tail "$resultdir"; die "mock rebuild failed for $(basename "$srpm") (logs in $resultdir)"; }
  fi
  local rpm name n=0
  while IFS= read -r rpm; do
    name=$(rpm -qp --qf '%{NAME}' "$rpm" 2>/dev/null) || die "cannot read $rpm"
    rm -f "$RPM_DIR/$name"-[0-9]*.rpm
    install -m 0644 "$rpm" "$RPM_DIR/$(basename "$rpm")"
    printf '%s\n' "$RPM_DIR/$(basename "$rpm")"; n=$((n + 1))
  done < <(find "$resultdir" -maxdepth 1 \( -name "*.$FEDORA_ARCH.rpm" -o -name '*.noarch.rpm' \) \
             ! -name '*-debuginfo-*' ! -name '*-debugsource-*' | sort)
  [ "$n" -gt 0 ] || { mock_tail "$resultdir"; die "mock produced no binary RPM from $(basename "$srpm") (logs in $resultdir)"; }
}

# mock_chain SRPM... — build several SRPMs in the $MOCK_CONFIG buildroot in the given order (`mock --chain`): the
# binary RPMs of each build enter a local repository the later builds resolve against, which is how
# iio-sensor-proxy gets libssc-devel before either package exists in Fedora. Every binary RPM (subpackages
# included) is copied into $RPM_DIR, replacing older builds of the same names. Needs createrepo_c on the host.
mock_chain() {
  local cfg="/etc/mock/$MOCK_CONFIG.cfg"
  [ -f "$cfg" ] || die "no mock config $cfg (install mock-core-configs, or set MOCK_CONFIG)"
  local resultdir="$WORK_DIR/mock-chain"
  as_root rm -rf "$resultdir"; mkdir -p "$resultdir"
  local -a mock=(mock)
  case " $(id -nG) " in *" mock "*) ;; *) mock=(sudo mock) ;; esac
  local -a args=(-r "$MOCK_CONFIG" --no-bootstrap-image --chain --localrepo "$resultdir" "$@")
  local names; names=$(printf '%s ' "${@##*/}")
  log "chain-building ${names}in the $MOCK_CONFIG buildroot (several minutes on the first run)"
  if ! "${mock[@]}" "${args[@]}" >"$resultdir/mock.out" 2>&1; then
    warn "mock failed with the default isolation; retrying with --isolation=simple"
    as_root rm -rf "$resultdir/results"
    "${mock[@]}" --isolation=simple "${args[@]}" >"$resultdir/mock-simple.out" 2>&1 \
      || { f=$(find "$resultdir" -name build.log -newer "$resultdir/mock.out" 2>/dev/null | head -1 || true)
           [ -n "$f" ] && tail -40 "$f" >&2; mock_tail "$resultdir"; die "mock chain build failed (logs in $resultdir)"; }
  fi
  local rpm name srpm
  while IFS= read -r rpm; do
    name=$(rpm -qp --qf '%{NAME}' "$rpm" 2>/dev/null) || die "cannot read $rpm"
    rm -f "$RPM_DIR/$name"-[0-9]*.rpm
    install -m 0644 "$rpm" "$RPM_DIR/$(basename "$rpm")"
  done < <(find "$resultdir" -name "*.$FEDORA_ARCH.rpm" -o -name '*.noarch.rpm' | sort)
  for srpm in "$@"; do
    name=$(rpm -qp --qf '%{NAME}' "$srpm")
    [ -n "$(rpm_of "$name")" ] || { mock_tail "$resultdir"; die "mock chain produced no $name binary RPM (logs in $resultdir)"; }
    printf '%s\n' "$(rpm_of "$name")"
  done
}

# Newest RPM of a package in $RPM_DIR, or empty. Never fails: callers test the result themselves.
rpm_of() { ls -t "$RPM_DIR/$1"-[0-9]*.rpm 2>/dev/null | head -1 || true; }

# support_addon — the support RPM's add-on package for this unit's device tree: sp11-surface-modem for the SKU with
# 5G, sp11-surface-lcd for the LCD model, nothing for the other OLED SKUs. Needs load_hardware.
support_addon() {
  case "$SP11_DTB" in
    "$SP11_DTB_5G") echo sp11-surface-modem ;;
    "$SP11_DTB_LCD") echo sp11-surface-lcd ;;
  esac
}

# support_rpms — the support packages this unit takes, one path per line: sp11-surface-support and its add-on
# (support_addon; step 30 builds all three from every build). Needs load_hardware; dies when one is missing.
support_rpms() {
  local n r
  for n in sp11-surface-support $(support_addon); do
    r=$(rpm_of "$n"); [ -n "$r" ] || die "no $n RPM in $RPM_DIR (run scripts/30-build-support-rpm.sh)"
    printf '%s\n' "$r"
  done
}

# config_fragment_holds FRAGMENT CONFIG — every line of a Kconfig fragment holds in CONFIG: a "CONFIG_X=v" line
# must appear verbatim, a "# CONFIG_X is not set" line must have no CONFIG_X= at all. Warns per violation and
# returns 1 without exiting, so the caller decides (step 20 dies, step 60 counts a failed check).
config_fragment_holds() {
  local frag=$1 cfg=$2 line sym rc=0
  while IFS= read -r line; do
    case "$line" in
      CONFIG_*=*)
        grep -qxF -- "$line" "$cfg" \
          || { warn "config policy: '$line' not in $cfg (actual: $(grep -E "^${line%%=*}=" "$cfg" || echo unset))"; rc=1; } ;;
      "# CONFIG_"*" is not set")
        sym=${line#"# "}; sym=${sym% is not set}
        ! grep -qE "^${sym}=" "$cfg" \
          || { warn "config policy: '$line' violated in $cfg (actual: $(grep -E "^${sym}=" "$cfg"))"; rc=1; } ;;
    esac
  done < "$frag"
  return $rc
}

# inputs_sha256 PATH... — one hash over every regular file below the given paths (content and path, the path
# relative to the repository where it lies inside it, sorted, so the value is the same in every checkout) followed
# by whatever lines stdin carries (values from sp11.conf). Steps 30 and 45 record it in the RPM they build and
# refuse to rebuild the same version from other inputs: dnf ignores a same-version rebuild. Callers without extra
# lines pass </dev/null.
inputs_sha256() {
  local p f
  for p in "$@"; do [ -e "$p" ] || die "inputs_sha256: no such path: $p"; done
  {
    for p in "$@"; do
      find "$p" -type f | LC_ALL=C sort | while IFS= read -r f; do
        printf '%s  %s\n' "$(sha256_of "$f")" "${f#"$SP11_ROOT/"}"
      done
    done
    cat
  } | sha256sum | cut -d' ' -f1
}

# kernel_patch_pin — refuse to go on without the pinned fork commit (a tarball of the repository has no index).
kernel_patch_pin() {
  [ -n "$KERNEL_PATCH_COMMIT" ] || die "no pinned kernel fork commit: linux-sp11 is not a submodule in this checkout's index"
}

# kernel_rev_sha256 — the content of the SP11 kernel revision: its number, the fragment's effective lines (as
# config_fragment_holds reads them) and the patch set's base commit and pinned head (a commit id fixes the tree and
# the history behind it). Comments do not count. sp11.conf pins it as KERNEL_SP11_REV_SHA256; step 20 compares, so
# neither the inputs nor the number can change alone.
kernel_rev_sha256() {
  kernel_patch_pin
  {
    printf 'KERNEL_SP11_REV=%s\n' "$KERNEL_SP11_REV"
    grep -E '^(CONFIG_[A-Za-z0-9_]+=|# CONFIG_[A-Za-z0-9_]+ is not set$)' "$PAYLOAD_DIR/$KERNEL_CONFIG_FRAGMENT" || true
    printf 'KERNEL_PATCH_BASE_COMMIT=%s\nKERNEL_PATCH_COMMIT=%s\n' "$KERNEL_PATCH_BASE_COMMIT" "$KERNEL_PATCH_COMMIT"
  } | sha256sum | cut -d' ' -f1
}

# kernel_series_check — the written series, applied to the base commit's tree the way kernel.spec applies it (all
# patches as one input to `git apply`), gives exactly the pinned commit's tree. Uses a throwaway index and works
# offline: the submodule holds every object of the commits step 10 fetched.
kernel_series_check() {
  local idx tree=""
  idx=$(mktemp -u "$WORK_DIR/kernel-series.XXXXXX.idx")
  if GIT_INDEX_FILE=$idx git -C "$KERNEL_PATCH_GIT" read-tree "$KERNEL_PATCH_BASE_COMMIT" \
     && cat "$KERNEL_PATCH_SERIES"/*.patch | GIT_INDEX_FILE=$idx git -C "$KERNEL_PATCH_GIT" apply --cached --whitespace=nowarn; then
    tree=$(GIT_INDEX_FILE=$idx git -C "$KERNEL_PATCH_GIT" write-tree)
  fi
  rm -f "$idx"
  [ -n "$tree" ] && [ "$tree" = "$(git -C "$KERNEL_PATCH_GIT" rev-parse "$KERNEL_PATCH_COMMIT^{tree}")" ]
}

# mounts_under DIR — mount targets strictly below DIR, one per line (empty when none). `findmnt -R` only
# descends from a mount point, so match the target prefix instead.
mounts_under() { findmnt -rn -o TARGET | awk -v p="$1/" 'index($0, p) == 1'; }
