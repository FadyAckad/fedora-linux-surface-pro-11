#!/usr/bin/bash
# The SP11 kernel's channels on Copr (docs/pipeline.md, Kernel channels). The beta project receives Copr's build of the
# pinned kernel revision and its signed boot image, for the device round; after the round the stable project receives
# copies of those builds, not rebuilds. .github/workflows/kernel.yml runs the actions on GitHub; they run as well on a
# host with copr-cli and the projects' owner's API token in ~/.config/copr. Each action can be run again: it takes
# over what Copr already has.
#   build    Copr builds the pinned kernel in the beta project from step 20's source RPM, and the Secure Boot stub
#            from its source RPM when the project lacks the stub's release; step 20 then checks Copr's packages
#   sign     step 25 signs the boot image of beta's kernel with beta's stub and the key in SECUREBOOT_KEY_DIR, then
#            the upload action
#   upload   Copr builds step 25's image in the beta project from its source RPM; Copr's package must carry the files
#            of step 25's
#   promote  the stable project receives copies of beta's builds of the kernel this checkout pins and of its image
#            (copr fork), once they are beta's newest and beta's newest support build is the version this checkout
#            holds: the fork copies every package's newest build, the support RPM's included
#   fetch    beta's packages of the pinned kernel and its image, when there is one, into build/rpms and beta's stub
#            into build/secureboot, for steps 25, 26 and 36 on this host
#   status   kernel=<state> and image=<state> of the pinned kernel's builds in the beta project (missing: none)
. "$(dirname "$0")/lib.sh"
require_cmd rpm2cpio cpio
. "$(dirname "$0")/copr-lib.sh"     # the Copr functions shared with scripts/support-channel.sh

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
    # kernel.spec's build switches (KERNEL_MOCK_OPTS), which step 20 passes to mock, are the chroot's in Copr.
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
  "$SP11_ROOT/scripts/20-build-kernel.sh"     # Copr's packages, checked as step 20 checks its own
  log "the beta project has kernel $KVR (build $kid)"
}

upload_action() {
  local srpm="$WORK_DIR/rpmbuild-sp11-kernel-secureboot/SRPMS/sp11-kernel-secureboot-$SECUREBOOT_IMAGE_EVR.src.rpm" id
  [ -s "$srpm" ] && [ -s "$RPM_DIR/$IMAGE_RPM" ] || die "no image of $KERNEL_ABI from step 25 on this host"
  id=$(submit "$srpm")
  wait_for "$id"
  fetch_files "$id" "$WORK_DIR/copr-$id" "$IMAGE_RPM"
  same_files "$RPM_DIR/$IMAGE_RPM" "$WORK_DIR/copr-$id/$IMAGE_RPM" || die "Copr's $IMAGE_RPM does not carry step 25's files"
  log "the beta project has the image $IVR (build $id), with the files step 25 checked"
}

sign_action() {
  local kid
  find_build "$BETA" sp11-kernel-secureboot "$IVR" succeeded
  [ ${#BUILD[@]} -eq 0 ] || { log "the beta project has the image $IVR (build ${BUILD[0]}): nothing to sign"; return 0; }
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

# copies_ready KID IID — the stable project's copies KID (kernel) and IID (image) exist and every file the
# comparison takes can be downloaded.
copies_ready() {
  local f
  if [ -z "$1" ] || [ -z "$2" ] || ! downloadable "$2" "$IMAGE_RPM"; then return 1; fi
  for f in "${KERNEL_FILES[@]}"; do downloadable "$1" "$f" || return 1; done
}

promote_action() {
  local kid iid k2="" i2="" n f ok=""
  find_build "$STABLE" kernel "$KVR" "$DONE"; k2=${BUILD[0]:-}
  find_build "$STABLE" sp11-kernel-secureboot "$IVR" "$DONE"; i2=${BUILD[0]:-}
  if [ -n "$k2" ] && [ -n "$i2" ]; then
    # Run again after a fork: no new fork, but the comparison.
    log "the stable project has kernel $KVR and its image: comparing them with the beta project's"
    find_build "$BETA" kernel "$KVR" succeeded; kid=${BUILD[0]:-}
    find_build "$BETA" sp11-kernel-secureboot "$IVR" succeeded; iid=${BUILD[0]:-}
    [ -n "$kid" ] && [ -n "$iid" ] || die "the beta project has no finished build of kernel $KVR or of its image"
  else
    # copr fork copies the newest finished build of each package: those must be the pinned ones.
    find_build "$BETA" kernel '' succeeded
    [ "${BUILD[2]:-}" = "$KVR" ] || die "the beta project's newest kernel is ${BUILD[2]:-none}, this checkout pins $KVR"
    kid=${BUILD[0]}
    find_build "$BETA" sp11-kernel-secureboot '' succeeded
    [ "${BUILD[2]:-}" = "$IVR" ] || die "the beta project's newest image is ${BUILD[2]:-none}, not $IVR ($0 sign)"
    iid=${BUILD[0]}
    # The fork copies the support RPM's newest build too (scripts/support-channel.sh builds it in the same projects):
    # a version still in its device round must not reach the stable project this way.
    find_build "$BETA" sp11-surface-support '' succeeded
    [ ${#BUILD[@]} -eq 0 ] || [ "${BUILD[2]}" = "$(support_vr)" ] \
      || die "the beta project's newest support build is ${BUILD[2]}, this checkout holds $(support_vr): merge that support version first"
    copr-cli fork "$BETA" "$STABLE" --confirm >/dev/null || die "copr fork $BETA $STABLE failed"
    log "copr fork $BETA $STABLE: waiting for the copies"
  fi
  # A fork's build records come at once and its files minutes later (about five on 2026-11-29).
  for n in $(seq 1 60); do
    find_build "$STABLE" kernel "$KVR" "$DONE"; k2=${BUILD[0]:-}
    find_build "$STABLE" sp11-kernel-secureboot "$IVR" "$DONE"; i2=${BUILD[0]:-}
    if copies_ready "$k2" "$i2"; then ok=1; break; fi
    sleep 60
  done
  [ -n "$ok" ] || die "the stable project's copies of kernel $KVR and its image are not complete after $n minutes"
  # The copies are the tested packages: the same files, whatever signature Copr gave them.
  fetch_files "$kid" "$WORK_DIR/copr-$kid" "${KERNEL_FILES[@]}"
  fetch_files "$k2" "$WORK_DIR/copr-$k2" "${KERNEL_FILES[@]}"
  fetch_files "$iid" "$WORK_DIR/copr-$iid" "$IMAGE_RPM"
  fetch_files "$i2" "$WORK_DIR/copr-$i2" "$IMAGE_RPM"
  for f in "${KERNEL_FILES[@]}"; do
    same_files "$WORK_DIR/copr-$kid/$f" "$WORK_DIR/copr-$k2/$f" || die "the stable project's $f differs from the beta project's"
  done
  same_files "$WORK_DIR/copr-$iid/$IMAGE_RPM" "$WORK_DIR/copr-$i2/$IMAGE_RPM" \
    || die "the stable project's $IMAGE_RPM differs from the beta project's"
  log "the stable project has kernel $KVR (build $k2) and its image (build $i2), the beta project's packages"
}

fetch_action() {
  find_build "$BETA" kernel "$KVR" succeeded
  [ ${#BUILD[@]} -gt 0 ] || die "the beta project has no finished build of kernel $KVR"
  take_kernel "${BUILD[0]}"
  stub_pins
  find_build "$BETA" sp11-secureboot-stub "${STUB_EXPECT%.fc*}" succeeded
  [ ${#BUILD[@]} -gt 0 ] || die "the beta project has no finished build of stub $STUB_TAG"
  take_stub "${BUILD[0]}"
  find_build "$BETA" sp11-kernel-secureboot "$IVR" succeeded
  if [ ${#BUILD[@]} -gt 0 ]; then
    fetch_files "${BUILD[0]}" "$WORK_DIR/copr-${BUILD[0]}" "$IMAGE_RPM"
    rm -f "$RPM_DIR"/sp11-kernel-secureboot-*.rpm
    install -m 0644 "$WORK_DIR/copr-${BUILD[0]}/$IMAGE_RPM" "$RPM_DIR/"
  fi
  log "kernel $KVR, stub $STUB_TAG and any image of the beta project in $RPM_DIR and $BUILD_DIR/secureboot"
}

status_action() {
  find_build "$BETA" kernel "$KVR"; printf 'kernel=%s\n' "${BUILD[1]:-missing}"
  find_build "$BETA" sp11-kernel-secureboot "$IVR"; printf 'image=%s\n' "${BUILD[1]:-missing}"
}

case "${1:-}" in
  build|sign|upload|promote|fetch|status) "$1_action" ;;
  *) die "usage: $0 build|sign|upload|promote|fetch|status" ;;
esac
