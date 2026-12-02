#!/usr/bin/bash
# Step 12: take from Copr the packages this checkout pins, so that the steps which build them find them in
# build/rpms and only check them (docs/pipeline.md, Download step):
#   the kernel's packages (step 20) and the support RPM's three (step 30), from the kernel's beta project, where every
#   version is built first; the stable project's copies carry another signature, and the signed image is tied to
#   the checksum of the beta project's kernel-core file
#   the packages channel's: libssc, hexagonrpc and iio-sensor-proxy (step 45) and libdisplay-info (step 47), from
#   its beta project
#   on a host with the Secure Boot key (SECUREBOOT_KEY_DIR): the stub and the signed boot image of that kernel (step
#   25); the image only when it records the inputs step 25 would build it from on this host, among them the unit's
#   device tree and this host's certificate
# A package build/rpms already holds in the pinned version stays; one Copr lacks is left to its step, which builds
# it. The step only reads, through Copr's public API, the projects of the account COPR_OWNER (sp11.conf): it needs
# no Copr account and no token. With FORCE=1, which makes the steps rebuild, it takes nothing.
. "$(dirname "$0")/lib.sh"

if [ "${FORCE:-0}" = 1 ]; then log "FORCE=1: nothing is taken from Copr"; exit 0; fi
. "$(dirname "$0")/copr-lib.sh"

## 1. The kernel
have=1; for f in "${KERNEL_FILES[@]}"; do [ -s "$RPM_DIR/$f" ] || have=""; done
if [ -n "$have" ]; then log "kernel $KVR: in $RPM_DIR"
else
  find_build "$BETA" kernel "$KVR" succeeded
  if [ ${#BUILD[@]} -gt 0 ]; then
    log "kernel $KVR: taking Copr build ${BUILD[0]} of $BETA"
    take_kernel "${BUILD[0]}"
  else log "kernel $KVR: no finished build in $BETA; step 20 builds it"; fi
fi

## 2. The support RPM
SVR=$(support_vr)
SUPPORT_FILES=("sp11-surface-support-$SVR.fc$FEDORA_RELEASE.$FEDORA_ARCH.rpm"
               "sp11-surface-modem-$SVR.fc$FEDORA_RELEASE.$FEDORA_ARCH.rpm"
               "sp11-surface-lcd-$SVR.fc$FEDORA_RELEASE.$FEDORA_ARCH.rpm")
have=1; for f in "${SUPPORT_FILES[@]}"; do [ -s "$RPM_DIR/$f" ] || have=""; done
if [ -n "$have" ]; then log "support $SVR: in $RPM_DIR"
else
  find_build "$BETA" sp11-surface-support "$SVR" succeeded
  if [ ${#BUILD[@]} -gt 0 ]; then
    log "support $SVR: taking Copr build ${BUILD[0]} of $BETA"
    fetch_files "${BUILD[0]}" "$WORK_DIR/copr-${BUILD[0]}" "${SUPPORT_FILES[@]}"
    rm -f "$RPM_DIR"/sp11-surface-support-[0-9]*.rpm "$RPM_DIR"/sp11-surface-modem-[0-9]*.rpm \
      "$RPM_DIR"/sp11-surface-lcd-[0-9]*.rpm
    for f in "${SUPPORT_FILES[@]}"; do install -m 0644 "$WORK_DIR/copr-${BUILD[0]}/$f" "$RPM_DIR/"; done
  else log "support $SVR: no finished build in $BETA; step 30 builds it"; fi
fi

## 3. The packages channel's (step 45 builds the chain again when one of its three is missing)
for p in $PACKAGES; do
  have=1; for f in ${PACKAGE_FILES[$p]}; do [ -s "$RPM_DIR/$f" ] || have=""; done
  if [ -n "$have" ]; then log "$p ${PACKAGE_VR[$p]}: in $RPM_DIR"; continue; fi
  find_build "$PACKAGES_BETA" "$p" "${PACKAGE_VR[$p]}" succeeded
  if [ ${#BUILD[@]} -gt 0 ]; then
    log "$p ${PACKAGE_VR[$p]}: taking Copr build ${BUILD[0]} of $PACKAGES_BETA"
    take_package "$p" "${BUILD[0]}"
  else log "$p ${PACKAGE_VR[$p]}: no finished build in $PACKAGES_BETA; step $([ "$p" = libdisplay-info ] && echo 47 || echo 45) builds it"; fi
done

## 4. The Secure Boot stub and the signed boot image, where step 25 would build them
CRT="$SECUREBOOT_KEY_DIR/sp11-mok.crt"
if [ ! -s "$SECUREBOOT_KEY_DIR/sp11-mok.key" ] || [ ! -s "$CRT" ]; then
  log "no Secure Boot key in $SECUREBOOT_KEY_DIR: stub and signed boot image are not taken"
  exit 0
fi
require_cmd openssl
load_hardware
stub_pins
if [ -s "$BUILD_DIR/secureboot/sp11-secureboot-stub-$STUB_EXPECT.$FEDORA_ARCH.rpm" ]; then log "stub $STUB_TAG: in $BUILD_DIR/secureboot"
else
  find_build "$BETA" sp11-secureboot-stub "${STUB_EXPECT%.fc*}" succeeded
  if [ ${#BUILD[@]} -gt 0 ]; then
    log "stub $STUB_TAG: taking Copr build ${BUILD[0]} of $BETA"
    take_stub "${BUILD[0]}"
  else log "stub $STUB_TAG: no finished build in $BETA; step 25 builds it"; fi
fi
KCORE="$RPM_DIR/kernel-core-$KERNEL_ABI.rpm"
if [ -s "$RPM_DIR/$IMAGE_RPM" ]; then log "image $IVR: in $RPM_DIR"
elif [ ! -s "$KCORE" ] || [ ! -s "$BUILD_DIR/secureboot/sp11-secureboot-stub-$STUB_EXPECT.$FEDORA_ARCH.rpm" ]; then
  log "image $IVR: not taken without Copr's kernel and stub; step 25 signs one"
else
  find_build "$IMAGE_BETA" sp11-kernel-secureboot "$IVR" succeeded
  if [ ${#BUILD[@]} -eq 0 ]; then log "image $IVR: no finished build in $IMAGE_BETA; step 25 signs one"
  else
    fetch_files "${BUILD[0]}" "$WORK_DIR/copr-${BUILD[0]}" "$IMAGE_RPM"
    recorded=$(rpm -qp --qf '%{DESCRIPTION}' "$WORK_DIR/copr-${BUILD[0]}/$IMAGE_RPM" 2>/dev/null | sed -n 's/^Inputs: //p' | head -1 || true)
    if [ "$recorded" = "$(secureboot_image_inputs "$KCORE" "$CRT")" ]; then
      log "image $IVR: taking Copr build ${BUILD[0]} of $IMAGE_BETA"
      rm -f "$RPM_DIR"/sp11-kernel-secureboot-*.rpm
      install -m 0644 "$WORK_DIR/copr-${BUILD[0]}/$IMAGE_RPM" "$RPM_DIR/"
    else
      log "image $IVR: Copr build ${BUILD[0]} of $IMAGE_BETA is built from other inputs than this host's (kernel package, stub, device tree or certificate): not taken; step 25 signs one"
    fi
  fi
fi
