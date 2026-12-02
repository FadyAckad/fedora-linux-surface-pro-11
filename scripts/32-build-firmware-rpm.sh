#!/usr/bin/bash
# Step 32: the DSP and GPU firmware package that Fedora's qcom-firmware-extract builds on a device from the Windows
# partition (docs/hardware.md, Firmware), built here from the host's Windows by the same tool, unmodified (pinned in
# sp11.conf), for the ISO's live root (step 50) and step 36. As on a device the support RPM's sp11-firmware-extract
# runs it, on a copy of the DriverStore's files without the CDSP's two, which qcom-firmware carries. Both run in
# bubblewrap with stand-ins for what only the device has: the device tree's model, read from the SP11 kernel's own
# tree; lsblk with an NTFS partition; mount, umount, dislocker and dracut as no-ops. The tool's rpm copies the package
# out instead of installing it, and its rpmbuild gets --target aarch64.
. "$(dirname "$0")/lib.sh"
require_cmd bwrap rpmbuild rpm2cpio cpio fdtget
load_hardware

TOOL_RPM="$CACHE_DIR/$QCOM_FIRMWARE_EXTRACT_RPM"
[ -s "$TOOL_RPM" ] || die "missing $TOOL_RPM (run scripts/10-fetch-sources.sh)"
verify_sha256 "$TOOL_RPM" "$QCOM_FIRMWARE_EXTRACT_SHA256"
FR="$WINDOWS_ROOT/Windows/System32/DriverStore/FileRepository"
[ -d "$FR" ] || die "Windows DriverStore not found at $FR (is Windows mounted at $WINDOWS_ROOT?)"
KC=$(rpm_of kernel-core); [ -n "$KC" ] || die "kernel-core RPM missing (run scripts/20-build-kernel.sh)"

S="$WORK_DIR/firmware-extract"
rm -rf "$S"; mkdir -p "$S/tool" "$S/dtb" "$S/bin" "$S/out"
( cd "$S/tool" && rpm2cpio "$TOOL_RPM" | cpio -idm --quiet ) || die "cannot unpack $QCOM_FIRMWARE_EXTRACT_RPM"
( cd "$S/dtb" && rpm2cpio "$KC" | cpio -id --quiet "*/modules/*/dtb/$SP11_DTB" ) \
  || die "cannot unpack $SP11_DTB from ${KC##*/}"
DTB=$(find "$S/dtb" -type f -name "${SP11_DTB##*/}" | head -1 || true)
[ -n "$DTB" ] || die "${KC##*/} has no $SP11_DTB"
MODEL=$(fdtget -t s "$DTB" / model) || die "$SP11_DTB has no model"
printf '%s\0' "$MODEL" > "$S/model"

# The disk as the tool sees it on this unit: Windows' ESP and C:, then Fedora's ESP, /boot and the LUKS root.
cat > "$S/bin/lsblk" <<'EOF'
#!/usr/bin/bash
printf '%s\n' "NAME FSTYPE" "nvme0n1 " "nvme0n1p1 vfat" "nvme0n1p2 ntfs" "nvme0n1p3 vfat" "nvme0n1p4 ext4" \
  "nvme0n1p5 crypto_LUKS"
EOF
for cmd in mount umount dislocker dracut; do printf '#!/usr/bin/bash\nexit 0\n' > "$S/bin/$cmd"; done
cat > "$S/bin/rpm" <<'EOF'
#!/usr/bin/bash
# The tool's rpm -Uvh of the package it built: copy the package out instead.
[ -f "${!#}" ] && cp -p "${!#}" "$FIRMWARE_OUT/"
EOF
cat > "$S/bin/rpmbuild" <<'EOF'
#!/usr/bin/bash
exec /usr/bin/rpmbuild --target aarch64 "$@"
EOF
chmod 0755 "$S/bin"/*

log "running ${QCOM_FIRMWARE_EXTRACT_RPM%.rpm} through sp11-firmware-extract on $FR for the model \"$MODEL\""
bwrap --dev-bind / / --tmpfs /proc --dir /proc/device-tree --ro-bind "$S/model" /proc/device-tree/model \
  --setenv PATH "$S/bin:$S/tool/usr/bin:/usr/bin:/usr/sbin" --setenv FIRMWARE_OUT "$S/out" --setenv TERM dumb \
  -- /usr/bin/bash "$PAYLOAD_DIR/sp11-firmware-extract" "$FR" >"$S/tool.log" 2>&1 \
  || { cat "$S/tool.log" >&2; die "sp11-firmware-extract failed"; }
F=$(ls "$S/out"/qcom-x1e-firmware-extracted-*.rpm 2>/dev/null | head -1 || true)
[ -n "$F" ] || { cat "$S/tool.log" >&2; die "qcom-firmware-extract built no package"; }

# The files the Denali tree requests, under Windows' names, but the CDSP's two: their copies here would come before
# qcom-firmware's, which the support RPM links. The support RPM also links the ADSP's device-tree image.
P=/usr/lib/firmware/updates/qcom/x1e80100/microsoft/Denali
for f in qcadsp8380.mbn adsp_dtbs.elf qcdxkmsuc8380.mbn qcvss8380.mbn; do
  rpm -qlp "$F" | grep -x "$P/$f.xz" >/dev/null || die "${F##*/} lacks $P/$f.xz"
done
for f in qccdsp8380.mbn cdsp_dtbs.elf; do
  if rpm -qlp "$F" | grep -x "$P/$f.xz" >/dev/null; then die "${F##*/} carries $P/$f.xz"; fi
done
rm -f "$RPM_DIR"/qcom-x1e-firmware-extracted-*.rpm
mkdir -p "$RPM_DIR"
install -m 0644 "$F" "$RPM_DIR/"
log "firmware package: $RPM_DIR/${F##*/} ($(rpm -qlp "$F" | wc -l) files)"
