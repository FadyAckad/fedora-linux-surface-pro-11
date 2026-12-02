# The Copr functions the channel scripts and the download step share (docs/pipeline.md, Kernel channels):
# scripts/kernel-channel.sh, scripts/support-channel.sh, scripts/packages-channel.sh and
# scripts/12-fetch-copr-rpms.sh read this after lib.sh. The projects live in the account COPR_OWNER of sp11.conf:
# the kernel's pair, the beta project for a device round and the stable project after it, the signed boot image's
# pair and the packages channel's pair. Reads go to Copr's public API and need no token, which is all the download
# step does; the channels write through copr-cli with that account's API token.
require_cmd curl python3 rpm

API="https://copr.fedorainfracloud.org/api_3"
BETA="$COPR_OWNER/$COPR_BETA"; STABLE="$COPR_OWNER/$COPR_STABLE"
IMAGE_BETA="$COPR_OWNER/$COPR_IMAGE_BETA"; IMAGE_STABLE="$COPR_OWNER/$COPR_IMAGE_STABLE"
PACKAGES_BETA="$COPR_OWNER/$COPR_PACKAGES_BETA"; PACKAGES_STABLE="$COPR_OWNER/$COPR_PACKAGES_STABLE"
ACTIVE='succeeded|forked|importing|pending|starting|running|waiting'  # a build that is done or on its way
DONE='succeeded|forked'

# find_build PROJECT PACKAGE [VERSION [STATES]] — BUILD=(<id> <state> <version>) of the newest build of PACKAGE in
# PROJECT (owner/name), of VERSION ('' for any) in one of STATES (a regular expression, default any); BUILD=() when
# there is none. Copr names a build's version without the dist tag. A failed query stops the script.
find_build() {
  local r
  r=$(curl -fsS "$API/build/list/?ownername=${1%%/*}&projectname=${1#*/}&packagename=$2&order=id&order_type=DESC&limit=100" \
      | python3 -I -c '
import json, re, sys
version, states = sys.argv[1], sys.argv[2] or ".*"
for b in json.load(sys.stdin)["items"]:
    v = re.sub(r"\.fc\d+$", "", b["source_package"]["version"] or "")
    if (not version or v == version) and re.fullmatch(states, b["state"]):
        print(b["id"], b["state"], v)
        break
' "${3:-}" "${4:-}")
  read -r -a BUILD <<<"$r"
}

# wait_for ID — until Copr build ID has ended; dies unless it succeeded.
wait_for() {
  local state last=""
  while :; do
    state=$(curl -fsS "$API/build/$1" | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["state"])' || echo unknown)
    [ "$state" = "$last" ] || log "Copr build $1: $state"
    last=$state
    case "$state" in
      succeeded|forked) return 0 ;;
      failed|canceled|skipped) die "Copr build $1 $state: https://copr.fedorainfracloud.org/coprs/build/$1/" ;;
    esac
    sleep 60
  done
}

# submit_to PROJECT SRPM [OPTION...] — Copr builds SRPM in PROJECT (owner/name) for COPR_CHROOT, with copr-cli
# build's OPTIONs; prints the build's id.
submit_to() {
  local out id
  out=$(copr-cli build "$1" "$2" --nowait -r "$COPR_CHROOT" --timeout "$COPR_TIMEOUT" "${@:3}") \
    || die "copr-cli build failed for $(basename "$2"): $out"
  id=$(sed -n 's/^Created builds: \([0-9]*\)$/\1/p' <<<"$out")
  [ -n "$id" ] || die "copr-cli build printed no build id for $(basename "$2"): $out"
  log "Copr build $id: $(basename "$2") in $1"
  printf '%s\n' "$id"
}

# submit SRPM — the same in the beta project.
submit() { submit_to "$BETA" "$1"; }

# fetch_files ID DIR FILE... — FILEs from the results of Copr build ID for COPR_CHROOT into DIR.
fetch_files() {
  local id=$1 dir=$2 url f; shift 2
  url=$(curl -fsS "$API/build-chroot/?build_id=$id&chrootname=$COPR_CHROOT" \
        | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["result_url"] or "")')
  [ -n "$url" ] || die "Copr build $id has no results for $COPR_CHROOT"
  mkdir -p "$dir"
  for f in "$@"; do
    curl -fsSL --retry 3 -o "$dir/$f" "${url%/}/$f" || die "cannot download $f of Copr build $id"
  done
}

# downloadable ID FILE — FILE of Copr build ID can be downloaded (a fork's copies come after their build records).
downloadable() {
  local url
  url=$(curl -fsS "$API/build-chroot/?build_id=$1&chrootname=$COPR_CHROOT" \
        | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["result_url"] or "")') || return 1
  [ -n "$url" ] && curl -fsSL -o /dev/null -r 0-0 "${url%/}/$2"
}

# same_files RPM RPM — the two packages carry the same files: paths, sizes, digests and modes.
same_files() {
  [ "$(rpm -qp --nosignature --dump "$1" | awk '{print $1, $2, $4, $5}' | sort)" = \
    "$(rpm -qp --nosignature --dump "$2" | awk '{print $1, $2, $4, $5}' | sort)" ]
}

# support_vr — the support RPM's version-release at Copr (no dist) that this checkout holds: step 30's VERSION,
# under the spec's release 1.
support_vr() {
  local v
  v=$(sed -n 's/^VERSION="\(.*\)"$/\1/p' "$SP11_ROOT/scripts/30-build-support-rpm.sh")
  [ -n "$v" ] || die "no VERSION in scripts/30-build-support-rpm.sh"
  printf '%s-1\n' "$v"
}

KVR="$KERNEL_FEDORA_VERSION-$KERNEL_FEDORA_RELEASE$KERNEL_BUILDID"     # the kernel's version-release at Copr (no dist)
IVR="$KERNEL_FEDORA_VERSION-$SECUREBOOT_IMAGE_RPM_RELEASE"            # the image's
IMAGE_RPM="sp11-kernel-secureboot-$SECUREBOOT_IMAGE_EVR.$FEDORA_ARCH.rpm"

KERNEL_FILES=()
for p in $KERNEL_PKGS; do KERNEL_FILES+=("$p-$KERNEL_ABI.rpm"); done

# take_kernel ID — the KERNEL_PKGS of Copr build ID into build/rpms, in place of other builds of the same names.
take_kernel() {
  local d="$WORK_DIR/copr-$1" p
  fetch_files "$1" "$d" "${KERNEL_FILES[@]}"
  for p in $KERNEL_PKGS; do
    rm -f "$RPM_DIR/$p"-[0-9]*.rpm
    install -m 0644 "$d/$p-$KERNEL_ABI.rpm" "$RPM_DIR/"
  done
}

# take_stub ID — the stub package of Copr build ID into build/secureboot, where step 25 takes it from.
take_stub() {
  local d="$WORK_DIR/copr-$1" f="sp11-secureboot-stub-$STUB_EXPECT.$FEDORA_ARCH.rpm"
  fetch_files "$1" "$d" "$f"
  mkdir -p "$BUILD_DIR/secureboot"
  rm -f "$BUILD_DIR"/secureboot/sp11-secureboot-stub-*.rpm
  install -m 0644 "$d/$f" "$BUILD_DIR/secureboot/"
}

# The stub's pins need Fedora's systemd source RPM (step 10 fetches it with the kernel's inputs).
stub_pins() {
  fetch "$SECUREBOOT_STUB_SRPM_URL" "$CACHE_DIR/$SECUREBOOT_STUB_SRPM"
  secureboot_stub_pins
}

# The packages channel's four packages, in the order Copr builds them (iio-sensor-proxy against libssc-devel), with
# the version-release at Copr (no dist) this checkout pins and the binary RPMs each build gives (PACKAGE_FILES, a
# list). The Fedora-based two take their version and Fedora's release from the pinned source RPM's name.
PACKAGES="libssc hexagonrpc iio-sensor-proxy libdisplay-info"
declare -A PACKAGE_VR=(
  [libssc]="$LIBSSC_VERSION-$LIBSSC_RPM_RELEASE"
  [hexagonrpc]="$HEXAGONRPC_VERSION-$HEXAGONRPC_RPM_RELEASE"
  [iio-sensor-proxy]="$(p=${IIO_SENSOR_PROXY_SRPM#iio-sensor-proxy-}; echo "${p%.fc*}.$IIO_SENSOR_PROXY_RPM_SUFFIX")"
  [libdisplay-info]="$(p=${LIBDISPLAY_INFO_SRPM#libdisplay-info-}; echo "${p%.fc*}.$LIBDISPLAY_INFO_RPM_SUFFIX")"
)
declare -A PACKAGE_FILES=()
for p in $PACKAGES; do PACKAGE_FILES[$p]="$p-${PACKAGE_VR[$p]}.fc$FEDORA_RELEASE.$FEDORA_ARCH.rpm"; done
PACKAGE_FILES[libssc]+=" libssc-devel-${PACKAGE_VR[libssc]}.fc$FEDORA_RELEASE.$FEDORA_ARCH.rpm"

# take_package PACKAGE ID — PACKAGE's binary RPMs of Copr build ID into build/rpms, in place of other builds of the
# same names.
take_package() {
  local d="$WORK_DIR/copr-$2" f
  # shellcheck disable=SC2086 # a list of file names
  fetch_files "$2" "$d" ${PACKAGE_FILES[$1]}
  for f in ${PACKAGE_FILES[$1]}; do
    rm -f "$RPM_DIR/${f%%-[0-9]*}"-[0-9]*.rpm
    install -m 0644 "$d/$f" "$RPM_DIR/"
  done
}
