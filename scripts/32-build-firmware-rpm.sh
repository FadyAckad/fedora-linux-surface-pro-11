#!/usr/bin/bash
. "$(dirname "$0")/lib.sh"
require_cmd bwrap rpmbuild rpm2cpio cpio fdtget
load_hardware

TOOL_RPM="$CACHE_DIR/$QCOM_FIRMWARE_EXTRACT_RPM"
[ -s "$TOOL_RPM" ] || die "missing $TOOL_RPM (run scripts/10-fetch-sources.sh)"
verify_sha256 "$TOOL_RPM" "$QCOM_FIRMWARE_EXTRACT_SHA256"
FR="$WINDOWS_ROOT/Windows/System32/DriverStore/FileRepository"
KC=$(rpm_of kernel-core); [ -n "$KC" ] || die "kernel-core RPM missing (run scripts/20-build-kernel.sh)"

S="$WORK_DIR/firmware-extract"
rm -rf "$S"; mkdir -p "$S/tool" "$S/dtb" "$S/bin" "$S/out"
if [ ! -d "$FR" ]; then
  MSI="$CACHE_DIR/$FIRMWARE_MSI"
  log "no Windows DriverStore at $FR: the files come from $FIRMWARE_MSI (617 MB)"
  fetch "$FIRMWARE_MSI_URL" "$MSI"
  verify_sha256 "$MSI" "$FIRMWARE_MSI_SHA256"
  require_cmd msiextract
  FR="$S/msi"
  msiextract -C "$FR" "$MSI" >/dev/null || die "cannot unpack $FIRMWARE_MSI"
  [ "$SP11_DTB" != "$SP11_DTB_LCD" ] || find "$FR" \( -name qcdxkmsuc8380.mbn -o -name qcvss8380.mbn \) -delete
fi
( cd "$S/tool" && rpm2cpio "$TOOL_RPM" | cpio -idm --quiet ) || die "cannot unpack $QCOM_FIRMWARE_EXTRACT_RPM"
( cd "$S/dtb" && rpm2cpio "$KC" | cpio -id --quiet "*/modules/*/dtb/$SP11_DTB" ) \
  || die "cannot unpack $SP11_DTB from ${KC##*/}"
DTB=$(find "$S/dtb" -type f -name "${SP11_DTB##*/}" | head -1 || true)
[ -n "$DTB" ] || die "${KC##*/} has no $SP11_DTB"
MODEL=$(fdtget -t s "$DTB" / model) || die "$SP11_DTB has no model"
printf '%s\0' "$MODEL" > "$S/model"

cat > "$S/bin/lsblk" <<'EOF'
#!/usr/bin/bash
printf '%s\n' "NAME FSTYPE" "nvme0n1 " "nvme0n1p1 vfat" "nvme0n1p2 ntfs" "nvme0n1p3 vfat" "nvme0n1p4 ext4" \
  "nvme0n1p5 crypto_LUKS"
EOF
for cmd in mount umount dislocker dracut; do printf '#!/usr/bin/bash\nexit 0\n' > "$S/bin/$cmd"; done
cat > "$S/bin/rpm" <<'EOF'
#!/usr/bin/bash
[ -f "${!#}" ] && cp -p "${!#}" "$FIRMWARE_OUT/"
EOF
cat > "$S/bin/rpmbuild" <<'EOF'
#!/usr/bin/bash
exec /usr/bin/rpmbuild --target aarch64 "$@"
EOF
chmod 0755 "$S/bin"/*

log "running ${QCOM_FIRMWARE_EXTRACT_RPM%.rpm} on $FR for the model \"$MODEL\""
bwrap --dev-bind / / --tmpfs /proc --dir /proc/device-tree --ro-bind "$S/model" /proc/device-tree/model \
  --setenv PATH "$S/bin:/usr/bin:/usr/sbin" --setenv FIRMWARE_OUT "$S/out" --setenv TERM dumb \
  -- /usr/bin/bash "$S/tool/usr/bin/qcom-firmware-extract" -d "$FR" >"$S/tool.log" 2>&1 \
  || { cat "$S/tool.log" >&2; die "qcom-firmware-extract failed"; }
F=$(ls "$S/out"/qcom-x1e-firmware-extracted-*.rpm 2>/dev/null | head -1 || true)
[ -n "$F" ] || { cat "$S/tool.log" >&2; die "qcom-firmware-extract built no package"; }

P=/usr/lib/firmware/updates/qcom/x1e80100/microsoft/Denali
WANT="qcadsp8380.mbn adsp_dtbs.elf qccdsp8380.mbn cdsp_dtbs.elf"
[ "$SP11_DTB" = "$SP11_DTB_LCD" ] || WANT="$WANT qcdxkmsuc8380.mbn qcvss8380.mbn"
for f in $WANT; do
  rpm -qlp "$F" | grep -x "$P/$f.xz" >/dev/null || die "${F##*/} lacks $P/$f.xz"
done
rm -f "$RPM_DIR"/qcom-x1e-firmware-extracted-*.rpm
mkdir -p "$RPM_DIR"
install -m 0644 "$F" "$RPM_DIR/"
log "firmware package: $RPM_DIR/${F##*/} ($(rpm -qlp "$F" | wc -l) files)"
