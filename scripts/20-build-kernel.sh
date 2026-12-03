#!/usr/bin/bash
. "$(dirname "$0")/lib.sh"
require_cmd rpm rpm2cpio cpio fdtget dtc modinfo depmod python3 zstd sha256sum

KDIR="$BUILD_DIR/kernel"
SRPM_IN="$CACHE_DIR/$KERNEL_SRPM"
mkdir -p "$KDIR"

REV_SHA=$(kernel_rev_sha256)
[ "$REV_SHA" = "${KERNEL_SP11_REV_SHA256:-}" ] \
  || die "payload/$KERNEL_CONFIG_FRAGMENT and the linux-sp11 pin (${KERNEL_PATCH_COMMIT:0:12}) do not match SP11 revision $KERNEL_SP11_REV (KERNEL_SP11_REV_SHA256 in sp11.conf); a changed patch set or fragment needs a new revision: set KERNEL_SP11_REV (1 for a new KERNEL_FEDORA_VERSION, the next number otherwise) and KERNEL_SP11_REV_SHA256=$REV_SHA"

[ -s "$SRPM_IN" ] || die "missing $SRPM_IN (run scripts/10-fetch-sources.sh)"
verify_sha256 "$SRPM_IN" "$KERNEL_SRPM_SHA256"

check_kernel_rpms() {
  local STOCK="$CACHE_DIR/$KERNEL_STOCK_CORE_RPM" STOCK_CONFIG="$KDIR/config-$KERNEL_FEDORA_VERSION-$KERNEL_FEDORA_RELEASE.fc$FEDORA_RELEASE"
  [ -s "$STOCK" ] || die "missing $STOCK (run scripts/10-fetch-sources.sh)"
  verify_sha256 "$STOCK" "$KERNEL_STOCK_CORE_SHA256"
  rpm2cpio "$STOCK" | cpio -i --quiet --to-stdout "./lib/modules/$KERNEL_FEDORA_VERSION-$KERNEL_FEDORA_RELEASE.fc$FEDORA_RELEASE.$FEDORA_ARCH/config" >"$STOCK_CONFIG" || true
  [ -s "$STOCK_CONFIG" ] || die "cannot read the configuration of $KERNEL_STOCK_CORE_RPM"
  for p in $KERNEL_PKGS; do
    r=$(rpm_of "$p")
    [ -n "$r" ] && [ "$(rpm -qp --qf '%{VERSION}-%{RELEASE}.%{ARCH}' "$r")" = "$KERNEL_ABI" ] || die "no $p RPM for $KERNEL_ABI"
  done
  CHK="$KDIR/check"
  rm -rf "$CHK"; mkdir -p "$CHK"
  for p in $KERNEL_PKGS; do ( cd "$CHK" && rpm2cpio "$(rpm_of "$p")" | cpio -idm --quiet ) || die "cannot unpack $p"; done
  MOD="$CHK/lib/modules/$KERNEL_ABI"; [ -d "$MOD" ] || MOD="$CHK/usr/lib/modules/$KERNEL_ABI"
  [ -s "$MOD/vmlinuz" ] || die "kernel-core lacks lib/modules/$KERNEL_ABI/vmlinuz"
  local moddir=${MOD#"$CHK"}; moddir=${moddir%/"$KERNEL_ABI"}
  depmod -b "$CHK" -m "$moddir" -o "$CHK/depmod" "$KERNEL_ABI" || die "depmod failed on the kernel packages"
  for dtb in "$SP11_DTB_OLED" "$SP11_DTB_5G" "$SP11_DTB_LCD"; do
    [ -s "$MOD/dtb/$dtb" ] || die "kernel-core lacks the device tree $dtb"
    dtb_compat=$(fdtget -t s "$MOD/dtb/$dtb" / compatible 2>/dev/null || true)
    if [ "$dtb" = "$SP11_DTB_LCD" ]; then model=denali-lcd; else model=denali-oled; fi
    [[ $dtb_compat == *microsoft,$model* ]] || die "DTB compatible check failed for $dtb: '$dtb_compat'"
    zap=$(fdtget -t s "$MOD/dtb/$dtb" /soc@0/gpu@3d00000/zap-shader firmware-name 2>/dev/null || true)
    [ "$zap" = qcom/x1e80100/microsoft/Denali/qcdxkmsuc8380.mbn ] || die "$dtb requests the zap shader '$zap'"
    dts=$(dtc -q -I dtb -O dts "$MOD/dtb/$dtb")
    grep -F 'compatible = "microsoft,mshw0485";' <<<"$dts" >/dev/null \
      || die "$dtb lacks the touch controller (patch set not applied?)"
    for c in sony,imx681 ovti,ov13858 st,vd55g0; do
      grep -F "compatible = \"$c\";" <<<"$dts" >/dev/null || die "$dtb lacks the $c camera sensor (patch set not applied?)"
    done
    grep -F 'led-names = "privacy";' <<<"$dts" >/dev/null || die "$dtb gives the front camera no privacy LED"
    pcie5=$(fdtget -t s "$MOD/dtb/$dtb" /soc@0/pcie@1c00000 status 2>/dev/null \
            || fdtget -t s "$MOD/dtb/$dtb" /soc@0/pci@1c00000 status 2>/dev/null || true)
    if [ "$dtb" = "$SP11_DTB_5G" ]; then
      [ "$pcie5" = okay ] || die "$dtb does not enable PCIe 5 (the modem)"
    else
      [ "$pcie5" = disabled ] || die "$dtb enables PCIe 5 ($pcie5); only the 5G tree may"
    fi
    missing=$(python3 "$SP11_ROOT/scripts/sync-state-drivers.py" "$MOD/dtb/$dtb" "$MOD/vmlinuz" \
              "$CHK/depmod$moddir/$KERNEL_ABI/modules.alias" "$MOD/modules.builtin.modinfo") \
      || die "no driver for these users of the RPMh power domains or the interconnect in $dtb; add it to kernel-local: $(printf '%s\n' "$missing" | tr '\n' ';')"
  done
  config_fragment_holds "$PAYLOAD_DIR/$KERNEL_CONFIG_FRAGMENT" "$MOD/config" || die "kernel-local did not survive Fedora's configuration processing"
  settings() { grep -E '^(CONFIG_[A-Za-z0-9_]+=|# CONFIG_[A-Za-z0-9_]+ is not set$)' "$1" \
    | grep -vE '^(# )?CONFIG_(BUILD_SALT|CC_VERSION_TEXT|GCC_VERSION|CLANG_VERSION|AS_VERSION|LD_VERSION|LLD_VERSION|PAHOLE_VERSION|RUSTC_VERSION|RUSTC_VERSION_TEXT|RUSTC_LLVM_VERSION|RUSTC_LLVM_MAJOR_VERSION|BINDGEN_VERSION_TEXT|CC_IS_[A-Z_]+|AS_IS_[A-Z_]+|LD_IS_[A-Z_]+|CC_CAN_[A-Z0-9_]+|CC_HAS_[A-Z0-9_]+|AS_HAS_[A-Z0-9_]+|LD_CAN_[A-Z0-9_]+|TOOLS_SUPPORT_[A-Z0-9_]+|RUSTC_HAS_[A-Z0-9_]+|PAHOLE_HAS_[A-Z0-9_]+)[= ]' | sort; }
  delta=$(diff <(settings "$STOCK_CONFIG") <(settings "$MOD/config") | grep -E '^[<>]' \
          | grep -vxF -f <(grep -E '^(CONFIG_|# CONFIG_)' "$PAYLOAD_DIR/$KERNEL_CONFIG_FRAGMENT" | sed 's/^/> /') \
          | grep -vE -f <(sed -nE 's/^(# )?(CONFIG_[A-Za-z0-9_]+)(=.*| is not set)$/^< (# )?\2( is not set|=)/p' \
                            "$PAYLOAD_DIR/$KERNEL_CONFIG_FRAGMENT") || true)
  [ -z "$delta" ] || die "the configuration differs from Fedora's $KERNEL_STOCK_CORE_RPM beyond kernel-local ('<' Fedora, '>' SP11): $(printf '%s\n' "$delta" | tr '\n' ';')"
  for m in mshw0485_touch soundwire-qcom snd-soc-wsa884x surface_aggregator_registry \
           qcom-camss i2c-qcom-cci camcc-x1e80100 imx681 ov13858 vd55g0 leds-qcom-flash leds-gpio; do
    find "$MOD" -name "$m.ko*" | grep . >/dev/null || die "module $m missing from the kernel packages"
  done
  modinfo -F parm "$(find "$MOD" -name 'mshw0485_touch.ko*' | head -1)" | grep '^ipts_hid_bridge:' >/dev/null \
    || die "mshw0485_touch has no ipts_hid_bridge parameter"
  modinfo -F parm "$(find "$MOD" -name 'soundwire-qcom.ko*' | head -1)" | grep '^sp11_feedback_active_offset2_zero:' >/dev/null \
    || die "soundwire-qcom has no sp11_feedback_active_offset2_zero parameter"
  log "kernel $KERNEL_ABI: configuration = Fedora's ${KERNEL_STOCK_CORE_RPM%.rpm} + kernel-local; DTBs ${SP11_DTB_OLED##*/}, ${SP11_DTB_5G##*/} and ${SP11_DTB_LCD##*/}"
  rm -rf "$CHK"
}

CACHED=$(rpm_of kernel-core)
if [ -n "$CACHED" ] && [ "${FORCE:-0}" != 1 ] && [ "${KERNEL_SRPM_ONLY:-0}" != 1 ]; then
  if [ "$(rpm -qp --qf '%{VERSION}-%{RELEASE}.%{ARCH}' "$CACHED" 2>/dev/null)" = "$KERNEL_ABI" ]; then
    log "kernel RPMs already built: $(basename "$CACHED") and its family (FORCE=1 to rebuild); checking them"
    check_kernel_rpms; exit 0
  fi
  log "cached $(basename "$CACHED") is not kernel $KERNEL_ABI; rebuilding"
fi

require_cmd rpmbuild
SRC="$KDIR/sources"
rm -rf "$SRC"; mkdir -p "$SRC"
( cd "$SRC" && rpm2cpio "$SRPM_IN" | cpio -idm --quiet ) || die "cannot unpack $KERNEL_SRPM"
for f in kernel.spec linux-kernel-test.patch kernel-local "kernel-$FEDORA_ARCH-fedora.config"; do
  [ -f "$SRC/$f" ] || die "$KERNEL_SRPM has no $f (kernel.spec layout changed?)"
done
[ ! -s "$SRC/linux-kernel-test.patch" ] || die "$KERNEL_SRPM ships a non-empty linux-kernel-test.patch"
[ -f "$KERNEL_PATCH_SERIES/.complete" ] || die "missing the SP11 patch series of $KERNEL_PATCH_COMMIT (run scripts/10-fetch-sources.sh)"
kernel_series_check || die "the SP11 series in $KERNEL_PATCH_SERIES does not rebuild the tree of $KERNEL_PATCH_COMMIT"
cat "$KERNEL_PATCH_SERIES"/*.patch > "$SRC/linux-kernel-test.patch"
[ "$(wc -l < "$SRC/linux-kernel-test.patch")" -gt 9 ] || die "the patch set is empty (kernel.spec ignores a test patch of 9 lines or fewer)"
cp "$PAYLOAD_DIR/$KERNEL_CONFIG_FRAGMENT" "$SRC/kernel-local"
[ "$(grep -c '^# define buildid \.local$' "$SRC/kernel.spec")" = 1 ] || die "kernel.spec has no single '# define buildid .local' line"
sed -i "s/^# define buildid \.local\$/%define buildid $KERNEL_BUILDID/" "$SRC/kernel.spec"
log "Fedora $KERNEL_SRPM + $(find "$KERNEL_PATCH_SERIES" -name '*.patch' | wc -l) SP11 patches (${KERNEL_PATCH_COMMIT:0:12}) + kernel-local, buildid $KERNEL_BUILDID"

TOP="$KDIR/rpmbuild"
rm -rf "$TOP"; mkdir -p "$TOP"/{BUILD,SRPMS}
rpmbuild -bs --define "_topdir $TOP" --define "_sourcedir $SRC" --define "_srcrpmdir $TOP/SRPMS" \
  --define "dist .fc$FEDORA_RELEASE" --define "fedora $FEDORA_RELEASE" "$SRC/kernel.spec" >"$KDIR/srpm.log" 2>&1 \
  || { tail -20 "$KDIR/srpm.log" >&2; die "rpmbuild -bs failed (log: $KDIR/srpm.log)"; }
SP11_SRPM="$TOP/SRPMS/kernel-$KERNEL_FEDORA_VERSION-$KERNEL_RPM_RELEASE.src.rpm"
[ -s "$SP11_SRPM" ] || die "rpmbuild -bs did not produce $(basename "$SP11_SRPM"): $(ls "$TOP/SRPMS")"
if [ "${KERNEL_SRPM_ONLY:-0}" = 1 ]; then log "source RPM: $SP11_SRPM"; exit 0; fi
require_cmd mock
# shellcheck disable=SC2086 # KERNEL_MOCK_OPTS is a list of options
mapfile -t BUILT < <(mock_rebuild_family "$SP11_SRPM" sp11-kernel $KERNEL_MOCK_OPTS)
log "built: $(printf '%s ' "${BUILT[@]##*/}")"
check_kernel_rpms
