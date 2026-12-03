#!/usr/bin/bash
. "$(dirname "$0")/lib.sh"
require_cmd rpm2cpio cpio gzip copr-cli
. "$(dirname "$0")/copr-lib.sh"

build_action() {
  local p srpm log missing=""
  local -a opts
  local -A id=()
  for p in $PACKAGES; do
    find_build "$PACKAGES_STABLE" "$p" "${PACKAGE_VR[$p]}" "$DONE"
    [ ${#BUILD[@]} -gt 0 ] || missing=1
  done
  [ -n "$missing" ] || { log "the stable project has the pinned packages: nothing to build"; return 0; }
  PACKAGES_ONLY=1 "$SP11_ROOT/scripts/10-fetch-sources.sh"
  SENSORS_SRPM_ONLY=1 "$SP11_ROOT/scripts/45-build-sensors-rpms.sh"
  LIBDISPLAY_INFO_SRPM_ONLY=1 "$SP11_ROOT/scripts/47-build-libdisplay-info-rpm.sh"
  for p in $PACKAGES; do
    find_build "$PACKAGES_BETA" "$p" "${PACKAGE_VR[$p]}" "$ACTIVE"
    if [ ${#BUILD[@]} -gt 0 ]; then
      id[$p]=${BUILD[0]}; log "the beta project has $p ${PACKAGE_VR[$p]}: build ${id[$p]} (${BUILD[1]})"; continue
    fi
    srpm="$WORK_DIR/rpmbuild-$p/SRPMS/$p-${PACKAGE_VR[$p]}.fc$FEDORA_RELEASE.src.rpm"
    [ -s "$srpm" ] || die "steps 45 and 47 left no $(basename "$srpm")"
    opts=()
    if [ "$p" = iio-sensor-proxy ]; then
      find_build "$PACKAGES_BETA" libssc "${PACKAGE_VR[libssc]}" succeeded
      [ ${#BUILD[@]} -gt 0 ] || opts=(--after-build-id "${id[libssc]}")
    fi
    id[$p]=$(submit_to "$PACKAGES_BETA" "$srpm" "${opts[@]}")
  done
  for p in $PACKAGES; do wait_for "${id[$p]}"; take_package "$p" "${id[$p]}"; done
  SENSORS_CHAIN_ONLY=1 "$SP11_ROOT/scripts/45-build-sensors-rpms.sh"
  "$SP11_ROOT/scripts/47-build-libdisplay-info-rpm.sh"
  log="$WORK_DIR/copr-${id[libdisplay-info]}/builder-live.log"
  fetch_files "${id[libdisplay-info]}" "${log%/*}" builder-live.log.gz
  gzip -dc "$log.gz" > "$log"
  for p in decode-asus-ux3405 print-asus-ux3405; do
    grep -E "libdisplay-info:$p +OK" "$log" >/dev/null || die "Copr's libdisplay-info build did not pass upstream's test $p"
  done
  grep -E '^Fail: +0 *$' "$log" >/dev/null \
    || die "upstream's test suite did not finish without a failure in Copr's libdisplay-info build"
  log "the beta project has $(for p in $PACKAGES; do printf '%s %s (build %s), ' "$p" "${PACKAGE_VR[$p]}" "${id[$p]}"; done | sed 's/, $//')"
}

copies_ready() {
  local p f
  for p in $PACKAGES; do
    find_build "$PACKAGES_STABLE" "$p" "${PACKAGE_VR[$p]}" "$DONE"; id2[$p]=${BUILD[0]:-}
    [ -n "${id2[$p]}" ] || return 1
    for f in ${PACKAGE_FILES[$p]}; do downloadable "${id2[$p]}" "$f" || return 1; done
  done
}

promote_action() {
  local p f n missing="" ok=""
  local -A id1=() id2=()
  for p in $PACKAGES; do
    find_build "$PACKAGES_STABLE" "$p" "${PACKAGE_VR[$p]}" "$DONE"
    [ ${#BUILD[@]} -gt 0 ] || missing=1
  done
  for p in $PACKAGES; do
    if [ -n "$missing" ]; then
      find_build "$PACKAGES_BETA" "$p" '' succeeded
      [ "${BUILD[2]:-}" = "${PACKAGE_VR[$p]}" ] \
        || die "the beta project's newest $p is ${BUILD[2]:-none}, this checkout pins ${PACKAGE_VR[$p]}"
    else
      find_build "$PACKAGES_BETA" "$p" "${PACKAGE_VR[$p]}" succeeded
      [ ${#BUILD[@]} -gt 0 ] || die "the beta project has no finished build of $p ${PACKAGE_VR[$p]}"
    fi
    id1[$p]=${BUILD[0]}
  done
  if [ -n "$missing" ]; then
    copr-cli fork "$PACKAGES_BETA" "$PACKAGES_STABLE" --confirm >/dev/null || die "copr fork $PACKAGES_BETA $PACKAGES_STABLE failed"
    log "copr fork $PACKAGES_BETA $PACKAGES_STABLE: waiting for the copies"
  else log "the stable project has the pinned packages: comparing them with the beta project's"; fi
  for n in $(seq 1 60); do
    if copies_ready; then ok=1; break; fi
    sleep 60
  done
  [ -n "$ok" ] || die "the stable project's copies of the pinned packages are not complete after $n minutes"
  for p in $PACKAGES; do
    # shellcheck disable=SC2086 # a list of file names
    fetch_files "${id1[$p]}" "$WORK_DIR/copr-${id1[$p]}" ${PACKAGE_FILES[$p]}
    # shellcheck disable=SC2086
    fetch_files "${id2[$p]}" "$WORK_DIR/copr-${id2[$p]}" ${PACKAGE_FILES[$p]}
    for f in ${PACKAGE_FILES[$p]}; do
      same_files "$WORK_DIR/copr-${id1[$p]}/$f" "$WORK_DIR/copr-${id2[$p]}/$f" \
        || die "the stable project's $f differs from the beta project's"
    done
  done
  log "the stable project has $(for p in $PACKAGES; do printf '%s %s (build %s), ' "$p" "${PACKAGE_VR[$p]}" "${id2[$p]}"; done | sed 's/, $//'), the beta project's packages"
}

fetch_action() {
  local p
  for p in $PACKAGES; do
    find_build "$PACKAGES_BETA" "$p" "${PACKAGE_VR[$p]}" succeeded
    [ ${#BUILD[@]} -gt 0 ] || die "the beta project has no finished build of $p ${PACKAGE_VR[$p]}"
    take_package "$p" "${BUILD[0]}"
  done
  log "the beta project's pinned packages in $RPM_DIR"
}

status_action() {
  local p
  for p in $PACKAGES; do
    find_build "$PACKAGES_BETA" "$p" "${PACKAGE_VR[$p]}"; printf '%s=%s\n' "$p" "${BUILD[1]:-missing}"
  done
}

case "${1:-}" in
  build|promote|fetch|status) "$1_action" ;;
  *) die "usage: $0 build|promote|fetch|status" ;;
esac
