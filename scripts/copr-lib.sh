# The Copr functions the channel scripts share (docs/pipeline.md, Kernel channels): scripts/kernel-channel.sh and
# scripts/support-channel.sh read this after lib.sh. Both write to the same two projects of the API token's
# account, the beta project for a device round and the stable project after it. Reads go to Copr's public API,
# writes through copr-cli.
require_cmd copr-cli curl python3 rpm

API="https://copr.fedorainfracloud.org/api_3"
OWNER=$(copr-cli whoami) || die "copr-cli found no valid API token in ~/.config/copr"
BETA="$OWNER/$COPR_BETA"; STABLE="$OWNER/$COPR_STABLE"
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

# submit_to PROJECT SRPM — Copr builds SRPM in PROJECT (owner/name) for COPR_CHROOT; prints the build's id.
submit_to() {
  local out id
  out=$(copr-cli build "$1" "$2" --nowait -r "$COPR_CHROOT" --timeout "$COPR_TIMEOUT") \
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
