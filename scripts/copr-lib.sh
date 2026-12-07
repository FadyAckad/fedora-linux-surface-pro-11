require_cmd curl python3 rpm

API="https://copr.fedorainfracloud.org/api_3"
BETA="$COPR_OWNER/$COPR_BETA"; STABLE="$COPR_OWNER/$COPR_STABLE"
IMAGE_BETA="$COPR_OWNER/$COPR_IMAGE_BETA"; IMAGE_STABLE="$COPR_OWNER/$COPR_IMAGE_STABLE"
PACKAGES_BETA="$COPR_OWNER/$COPR_PACKAGES_BETA"; PACKAGES_STABLE="$COPR_OWNER/$COPR_PACKAGES_STABLE"
ACTIVE='succeeded|forked|importing|pending|starting|running|waiting'
DONE='succeeded|forked'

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

submit_to() {
  local out id
  out=$(copr-cli build "$1" "$2" --nowait -r "$COPR_CHROOT" --timeout "$COPR_TIMEOUT" "${@:3}") \
    || die "copr-cli build failed for $(basename "$2"): $out"
  id=$(sed -n 's/^Created builds: \([0-9]*\)$/\1/p' <<<"$out")
  [ -n "$id" ] || die "copr-cli build printed no build id for $(basename "$2"): $out"
  log "Copr build $id: $(basename "$2") in $1"
  printf '%s\n' "$id"
}

submit() { submit_to "$BETA" "$1"; }

copr_keyring() {
  local p
  KEYRING="$WORK_DIR/copr-keys"
  rm -rf "$KEYRING"
  mkdir -p "$KEYRING"
  for p in "$COPR_BETA" "$COPR_STABLE" "$COPR_IMAGE_BETA" "$COPR_IMAGE_STABLE" "$COPR_PACKAGES_BETA" "$COPR_PACKAGES_STABLE"; do
    curl -fsSL --retry 3 -o "$KEYRING/$p.asc" "https://download.copr.fedorainfracloud.org/results/$COPR_OWNER/$p/pubkey.gpg" \
      || die "cannot download the Copr key of $p"
    rpmkeys --dbpath "$KEYRING" --import "$KEYRING/$p.asc" || die "cannot import the Copr key of $p"
  done
  [ "$(rpmkeys --dbpath "$KEYRING" --list | cut -d' ' -f1 | sort)" = "$(for p in $COPR_KEYS; do echo "$p"; done | sort)" ] \
    || die "the Copr projects' keys are not the ones COPR_KEYS in sp11.conf pins"
}

fetch_files() {
  local id=$1 dir=$2 url f; shift 2
  url=$(curl -fsS "$API/build-chroot/?build_id=$id&chrootname=$COPR_CHROOT" \
        | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["result_url"] or "")')
  [ -n "$url" ] || die "Copr build $id has no results for $COPR_CHROOT"
  mkdir -p "$dir"
  for f in "$@"; do
    curl -fsSL --retry 3 -o "$dir/$f" "${url%/}/$f" || die "cannot download $f of Copr build $id"
    case $f in
      *.rpm)
        [ -n "${KEYRING:-}" ] || copr_keyring
        [ "$(rpmkeys --dbpath "$KEYRING" -K "$dir/$f")" = "$dir/$f: digests signatures OK" ] \
          || die "$f of Copr build $id is not signed with a key COPR_KEYS pins" ;;
    esac
  done
}

downloadable() {
  local url
  url=$(curl -fsS "$API/build-chroot/?build_id=$1&chrootname=$COPR_CHROOT" \
        | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["result_url"] or "")') || return 1
  [ -n "$url" ] && curl -fsSL -o /dev/null -r 0-0 "${url%/}/$2"
}

same_files() {
  [ "$(rpm -qp --nosignature --dump "$1" | awk '{print $1, $2, $4, $5}' | sort)" = \
    "$(rpm -qp --nosignature --dump "$2" | awk '{print $1, $2, $4, $5}' | sort)" ]
}

support_vr() {
  local v
  v=$(sed -n 's/^VERSION="\(.*\)"$/\1/p' "$SP11_ROOT/scripts/30-build-support-rpm.sh")
  [ -n "$v" ] || die "no VERSION in scripts/30-build-support-rpm.sh"
  printf '%s-1\n' "$v"
}

KVR="$KERNEL_FEDORA_VERSION-$KERNEL_FEDORA_RELEASE$KERNEL_BUILDID"
IVR="$KERNEL_FEDORA_VERSION-$SECUREBOOT_IMAGE_RPM_RELEASE"
IMAGE_RPM="sp11-kernel-secureboot-$SECUREBOOT_IMAGE_EVR.$FEDORA_ARCH.rpm"

KERNEL_FILES=()
for p in $KERNEL_PKGS; do KERNEL_FILES+=("$p-$KERNEL_ABI.rpm"); done

take_kernel() {
  local d="$WORK_DIR/copr-$1" p
  fetch_files "$1" "$d" "${KERNEL_FILES[@]}"
  for p in $KERNEL_PKGS; do
    rm -f "$RPM_DIR/$p"-[0-9]*.rpm
    install -m 0644 "$d/$p-$KERNEL_ABI.rpm" "$RPM_DIR/"
  done
}

take_stub() {
  local d="$WORK_DIR/copr-$1" f="sp11-secureboot-stub-$STUB_EXPECT.$FEDORA_ARCH.rpm"
  fetch_files "$1" "$d" "$f"
  mkdir -p "$BUILD_DIR/secureboot"
  rm -f "$BUILD_DIR"/secureboot/sp11-secureboot-stub-*.rpm
  install -m 0644 "$d/$f" "$BUILD_DIR/secureboot/"
}

stub_pins() {
  fetch "$SECUREBOOT_STUB_SRPM_URL" "$CACHE_DIR/$SECUREBOOT_STUB_SRPM"
  secureboot_stub_pins
}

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

take_package() {
  local d="$WORK_DIR/copr-$2" f
  # shellcheck disable=SC2086 # a list of file names
  fetch_files "$2" "$d" ${PACKAGE_FILES[$1]}
  for f in ${PACKAGE_FILES[$1]}; do
    rm -f "$RPM_DIR/${f%%-[0-9]*}"-[0-9]*.rpm
    install -m 0644 "$d/$f" "$RPM_DIR/"
  done
}
