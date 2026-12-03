#!/usr/bin/bash
. "$(dirname "$0")/lib.sh"
require_cmd rpm2cpio cpio copr-cli
. "$(dirname "$0")/copr-lib.sh"

build_action() {
  local kid sid srpm opts=""
  find_build "$STABLE" kernel "$KVR" "$DONE"
  [ ${#BUILD[@]} -eq 0 ] || { log "the stable project has kernel $KVR (build ${BUILD[0]}): nothing to build"; return 0; }
  KERNEL_ONLY=1 "$SP11_ROOT/scripts/10-fetch-sources.sh"
  stub_pins
  find_build "$BETA" sp11-secureboot-stub "${STUB_EXPECT%.fc*}" "$ACTIVE"
  if [ ${#BUILD[@]} -gt 0 ]; then sid=${BUILD[0]}; log "the beta project has stub $STUB_TAG: build $sid (${BUILD[1]})"
  else srpm=$(secureboot_stub_srpm); sid=$(submit "$srpm"); fi
  find_build "$BETA" kernel "$KVR" "$ACTIVE"
  if [ ${#BUILD[@]} -gt 0 ]; then kid=${BUILD[0]}; log "the beta project has kernel $KVR: build $kid (${BUILD[1]})"
  else
    read -r -a o <<<"$KERNEL_MOCK_OPTS"
    while [ ${#o[@]} -ge 2 ]; do
      case "${o[0]}" in --with) opts+=" --rpmbuild-with ${o[1]}" ;; --without) opts+=" --rpmbuild-without ${o[1]}" ;;
                        *) die "KERNEL_MOCK_OPTS: ${o[0]} is neither --with nor --without" ;; esac
      o=("${o[@]:2}")
    done
    # shellcheck disable=SC2086 # a list of options
    copr-cli edit-chroot "$BETA/$COPR_CHROOT" $opts >/dev/null || die "cannot set the build switches of $BETA/$COPR_CHROOT"
    KERNEL_SRPM_ONLY=1 "$SP11_ROOT/scripts/20-build-kernel.sh"
    kid=$(submit "$BUILD_DIR/kernel/rpmbuild/SRPMS/kernel-$KVR.fc$FEDORA_RELEASE.src.rpm")
  fi
  wait_for "$sid"
  wait_for "$kid"
  take_kernel "$kid"
  "$SP11_ROOT/scripts/20-build-kernel.sh"
  log "the beta project has kernel $KVR (build $kid)"
}

upload_action() {
  local srpm="$WORK_DIR/rpmbuild-sp11-kernel-secureboot/SRPMS/sp11-kernel-secureboot-$SECUREBOOT_IMAGE_EVR.src.rpm" id
  [ -s "$srpm" ] && [ -s "$RPM_DIR/$IMAGE_RPM" ] || die "no image of $KERNEL_ABI from step 25 on this host"
  id=$(submit_to "$IMAGE_BETA" "$srpm")
  wait_for "$id"
  fetch_files "$id" "$WORK_DIR/copr-$id" "$IMAGE_RPM"
  same_files "$RPM_DIR/$IMAGE_RPM" "$WORK_DIR/copr-$id/$IMAGE_RPM" || die "Copr's $IMAGE_RPM does not carry step 25's files"
  log "the image's beta project has the image $IVR (build $id), with the files step 25 checked"
}

sign_action() {
  local kid
  find_build "$IMAGE_BETA" sp11-kernel-secureboot "$IVR" succeeded
  [ ${#BUILD[@]} -eq 0 ] || { log "the image's beta project has the image $IVR (build ${BUILD[0]}): nothing to sign"; return 0; }
  find_build "$BETA" kernel "$KVR" succeeded
  [ ${#BUILD[@]} -gt 0 ] || die "the beta project has no finished build of kernel $KVR ($0 build)"
  kid=${BUILD[0]}
  stub_pins
  find_build "$BETA" sp11-secureboot-stub "${STUB_EXPECT%.fc*}" succeeded
  [ ${#BUILD[@]} -gt 0 ] || die "the beta project has no finished build of stub $STUB_TAG ($0 build)"
  take_stub "${BUILD[0]}"
  take_kernel "$kid"
  "$SP11_ROOT/scripts/25-build-secureboot-rpms.sh"
  upload_action
}

copies_ready() {
  local f
  if [ -z "$1" ] || [ -z "$2" ] || ! downloadable "$2" "$IMAGE_RPM"; then return 1; fi
  for f in "${KERNEL_FILES[@]}"; do downloadable "$1" "$f" || return 1; done
}

promote_action() {
  local kid iid k2="" i2="" n f ok=""
  find_build "$STABLE" kernel "$KVR" "$DONE"; k2=${BUILD[0]:-}
  find_build "$IMAGE_STABLE" sp11-kernel-secureboot "$IVR" "$DONE"; i2=${BUILD[0]:-}
  if [ -n "$k2" ]; then
    find_build "$BETA" kernel "$KVR" succeeded
    [ ${#BUILD[@]} -gt 0 ] || die "the beta project has no finished build of kernel $KVR"
  else
    find_build "$BETA" kernel '' succeeded
    [ "${BUILD[2]:-}" = "$KVR" ] || die "the beta project's newest kernel is ${BUILD[2]:-none}, this checkout pins $KVR"
  fi
  kid=${BUILD[0]}
  if [ -n "$i2" ]; then
    find_build "$IMAGE_BETA" sp11-kernel-secureboot "$IVR" succeeded
    [ ${#BUILD[@]} -gt 0 ] || die "the image's beta project has no finished build of the image $IVR"
  else
    find_build "$IMAGE_BETA" sp11-kernel-secureboot '' succeeded
    [ "${BUILD[2]:-}" = "$IVR" ] || die "the image's beta project's newest image is ${BUILD[2]:-none}, not $IVR ($0 sign)"
  fi
  iid=${BUILD[0]}
  if [ -z "$k2" ]; then
    find_build "$BETA" sp11-surface-support '' succeeded
    [ ${#BUILD[@]} -eq 0 ] || [ "${BUILD[2]}" = "$(support_vr)" ] \
      || die "the beta project's newest support build is ${BUILD[2]}, this checkout holds $(support_vr): merge that support version first"
    copr-cli fork "$BETA" "$STABLE" --confirm >/dev/null || die "copr fork $BETA $STABLE failed"
    log "copr fork $BETA $STABLE: waiting for the copies"
  fi
  if [ -z "$i2" ]; then
    copr-cli fork "$IMAGE_BETA" "$IMAGE_STABLE" --confirm >/dev/null || die "copr fork $IMAGE_BETA $IMAGE_STABLE failed"
    log "copr fork $IMAGE_BETA $IMAGE_STABLE: waiting for the copy"
  fi
  [ -z "$k2" ] || [ -z "$i2" ] \
    || log "the stable projects have kernel $KVR and its image: comparing them with the beta projects'"
  for n in $(seq 1 60); do
    find_build "$STABLE" kernel "$KVR" "$DONE"; k2=${BUILD[0]:-}
    find_build "$IMAGE_STABLE" sp11-kernel-secureboot "$IVR" "$DONE"; i2=${BUILD[0]:-}
    if copies_ready "$k2" "$i2"; then ok=1; break; fi
    sleep 60
  done
  [ -n "$ok" ] || die "the stable projects' copies of kernel $KVR and its image are not complete after $n minutes"
  fetch_files "$kid" "$WORK_DIR/copr-$kid" "${KERNEL_FILES[@]}"
  fetch_files "$k2" "$WORK_DIR/copr-$k2" "${KERNEL_FILES[@]}"
  fetch_files "$iid" "$WORK_DIR/copr-$iid" "$IMAGE_RPM"
  fetch_files "$i2" "$WORK_DIR/copr-$i2" "$IMAGE_RPM"
  for f in "${KERNEL_FILES[@]}"; do
    same_files "$WORK_DIR/copr-$kid/$f" "$WORK_DIR/copr-$k2/$f" || die "the stable project's $f differs from the beta project's"
  done
  same_files "$WORK_DIR/copr-$iid/$IMAGE_RPM" "$WORK_DIR/copr-$i2/$IMAGE_RPM" \
    || die "the image's stable project's $IMAGE_RPM differs from its beta project's"
  log "the stable projects have kernel $KVR (build $k2) and its image (build $i2), the beta projects' packages"
}

fetch_action() {
  find_build "$BETA" kernel "$KVR" succeeded
  [ ${#BUILD[@]} -gt 0 ] || die "the beta project has no finished build of kernel $KVR"
  take_kernel "${BUILD[0]}"
  stub_pins
  find_build "$BETA" sp11-secureboot-stub "${STUB_EXPECT%.fc*}" succeeded
  [ ${#BUILD[@]} -gt 0 ] || die "the beta project has no finished build of stub $STUB_TAG"
  take_stub "${BUILD[0]}"
  find_build "$IMAGE_BETA" sp11-kernel-secureboot "$IVR" succeeded
  if [ ${#BUILD[@]} -gt 0 ]; then
    fetch_files "${BUILD[0]}" "$WORK_DIR/copr-${BUILD[0]}" "$IMAGE_RPM"
    rm -f "$RPM_DIR"/sp11-kernel-secureboot-*.rpm
    install -m 0644 "$WORK_DIR/copr-${BUILD[0]}/$IMAGE_RPM" "$RPM_DIR/"
  fi
  log "kernel $KVR, stub $STUB_TAG and any image of the beta projects in $RPM_DIR and $BUILD_DIR/secureboot"
}

status_action() {
  find_build "$BETA" kernel "$KVR"; printf 'kernel=%s\n' "${BUILD[1]:-missing}"
  find_build "$IMAGE_BETA" sp11-kernel-secureboot "$IVR"; printf 'image=%s\n' "${BUILD[1]:-missing}"
}

case "${1:-}" in
  build|sign|upload|promote|fetch|status) "$1_action" ;;
  *) die "usage: $0 build|sign|upload|promote|fetch|status" ;;
esac
