#!/usr/bin/bash
. "$(dirname "$0")/lib.sh"
require_cmd copr-cli
. "$(dirname "$0")/copr-lib.sh"

PKG=sp11-surface-support
SVR=$(support_vr)
FILES=("$PKG-$SVR.fc$FEDORA_RELEASE.$FEDORA_ARCH.rpm" "sp11-surface-modem-$SVR.fc$FEDORA_RELEASE.$FEDORA_ARCH.rpm"
       "sp11-surface-lcd-$SVR.fc$FEDORA_RELEASE.$FEDORA_ARCH.rpm")

inputs() { fetch "$AUDIO_TOPOLOGY_URL" "$CACHE_DIR/$AUDIO_TOPOLOGY_FILE"; }

source_rpm() {
  local s="$WORK_DIR/rpmbuild-$PKG/SRPMS/$PKG-$SVR.fc$FEDORA_RELEASE.src.rpm"
  SUPPORT_SRPM_ONLY=1 "$SP11_ROOT/scripts/30-build-support-rpm.sh" >&2
  [ -s "$s" ] || die "step 30 left no $(basename "$s")"
  printf '%s\n' "$s"
}

same_package() {
  same_files "$1" "$2" \
    && [ "$(rpm -qp --nosignature --scripts --triggers --requires --provides "$1")" = \
         "$(rpm -qp --nosignature --scripts --triggers --requires --provides "$2")" ]
}

build_action() {
  local id srpm f
  find_build "$STABLE" "$PKG" "$SVR" "$DONE"
  [ ${#BUILD[@]} -eq 0 ] || { log "the stable project has support $SVR (build ${BUILD[0]}): nothing to build"; return 0; }
  inputs
  find_build "$BETA" "$PKG" "$SVR" "$ACTIVE"
  if [ ${#BUILD[@]} -gt 0 ]; then id=${BUILD[0]}; log "the beta project has support $SVR: build $id (${BUILD[1]})"
  else srpm=$(source_rpm); id=$(submit "$srpm"); fi
  wait_for "$id"
  fetch_files "$id" "$WORK_DIR/copr-$id" "${FILES[@]}"
  "$SP11_ROOT/scripts/30-build-support-rpm.sh"
  for f in "${FILES[@]}"; do
    same_package "$RPM_DIR/$f" "$WORK_DIR/copr-$id/$f" || die "Copr's $f differs from this checkout's build"
  done
  log "the beta project has support $SVR (build $id), with the files of this checkout's build"
}

promote_action() {
  local bid sid srpm f
  find_build "$BETA" "$PKG" "$SVR" succeeded
  [ ${#BUILD[@]} -gt 0 ] \
    || die "the beta project has no finished build of support $SVR: a support version goes through a branch sp11-support-* and its device round first"
  bid=${BUILD[0]}
  find_build "$STABLE" "$PKG" "$SVR" "$ACTIVE"
  if [ ${#BUILD[@]} -gt 0 ]; then sid=${BUILD[0]}; log "the stable project has support $SVR: build $sid (${BUILD[1]})"
  else inputs; srpm=$(source_rpm); sid=$(submit_to "$STABLE" "$srpm"); fi
  wait_for "$sid"
  fetch_files "$bid" "$WORK_DIR/copr-$bid" "${FILES[@]}"
  fetch_files "$sid" "$WORK_DIR/copr-$sid" "${FILES[@]}"
  for f in "${FILES[@]}"; do
    same_package "$WORK_DIR/copr-$bid/$f" "$WORK_DIR/copr-$sid/$f" || die "the stable project's $f differs from the beta project's"
  done
  log "the stable project has support $SVR (build $sid), the beta project's packages (build $bid)"
}

fetch_action() {
  local f
  find_build "$BETA" "$PKG" "$SVR" succeeded
  [ ${#BUILD[@]} -gt 0 ] || die "the beta project has no finished build of support $SVR"
  fetch_files "${BUILD[0]}" "$WORK_DIR/copr-${BUILD[0]}" "${FILES[@]}"
  rm -f "$RPM_DIR/$PKG"-[0-9]*.rpm "$RPM_DIR"/sp11-surface-modem-[0-9]*.rpm "$RPM_DIR"/sp11-surface-lcd-[0-9]*.rpm
  for f in "${FILES[@]}"; do install -m 0644 "$WORK_DIR/copr-${BUILD[0]}/$f" "$RPM_DIR/"; done
  log "support $SVR of the beta project (build ${BUILD[0]}) in $RPM_DIR"
}

status_action() {
  find_build "$BETA" "$PKG" "$SVR"; printf 'support=%s\n' "${BUILD[1]:-missing}"
}

case "${1:-}" in
  build|promote|fetch|status) "$1_action" ;;
  *) die "usage: $0 build|promote|fetch|status" ;;
esac
