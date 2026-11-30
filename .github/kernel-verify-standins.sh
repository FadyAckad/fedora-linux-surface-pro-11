#!/usr/bin/bash
# Stand-ins for the tested unit's data, for the kernel workflow's verify job (.github/workflows/kernel.yml), which
# builds the support RPM (step 30) and runs steps 36 and 26 on a checkout without any unit's data:
#   - build/hardware.env with the 5G OLED model's own values (README.md, Status and scope) and placeholders for the
#     two per-unit ones, the Bluetooth address and the firmware version;
#   - a stand-in of the package Fedora's qcom-firmware-extract builds on a device from the Windows partition: its
#     six Denali files, xz-compressed under Windows' names, as placeholder ELF images. Step 36 installs it before
#     the support RPM, whose links and dracut policy put them into the initramfs; steps 36 and 26 never start a DSP
#     or the GPU.
# Prints the stand-in package's path. Refuses a hardware.env without this script's mark: that one belongs to a unit.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
HW="$ROOT/build/hardware.env"
MARK="# stand-in of .github/kernel-verify-standins.sh"
if [ -e "$HW" ] && [ "$(head -n 1 "$HW")" != "$MARK" ]; then
  echo "kernel-verify-standins: $HW belongs to a unit; refusing to replace it" >&2
  exit 1
fi
mkdir -p "$ROOT/build"
cat > "$HW" <<EOF
$MARK
SP11_PRODUCT="Microsoft Surface Pro with 5G, 11th Edition"
SP11_SKU="Surface_Pro_with_5G_11th_Edition_2077"
SP11_FAMILY="Surface"
SP11_BOARD_VENDOR="Microsoft Corporation"
SP11_BOARD_NAME="Microsoft Surface Pro with 5G, 11th Edition"
SP11_CPU="Snapdragon(R) X 12-core X1E80100 @ 3.40 GHz"
SP11_BIOS="0.0.0"
SP11_PANEL_VENDOR="SDC"
SP11_BT_MAC="AA:BB:CC:DD:EE:FF"
SP11_UCM_DMI_INFO="Microsoft Corporation-Surface-Microsoft Surface Pro with 5G, 11th Edition"
SP11_DTB_SELECTED="qcom/x1e80100-microsoft-denali-oled-5g.dtb"
EOF
S="$ROOT/build/work/standin-firmware"
P=usr/lib/firmware/updates/qcom/x1e80100/microsoft/Denali
rm -rf "$S"
mkdir -p "$S/root/$P" "$S/rpmbuild"
for f in qcadsp8380.mbn adsp_dtbs.elf qccdsp8380.mbn cdsp_dtbs.elf qcdxkmsuc8380.mbn qcvss8380.mbn; do
  xz -C crc32 -c /usr/bin/true > "$S/root/$P/$f.xz"
done
cat > "$S/standin.spec" <<EOF
Name:      qcom-x1e-firmware-extracted-x1e80100-microsoft-denali
Version:   0
Release:   1.standin
Summary:   Stand-in of the firmware package qcom-firmware-extract builds
License:   LicenseRef-Undefined
BuildArch: aarch64

%description
Placeholder ELF images under the paths of the package qcom-firmware-extract builds, for the verify job.

%install
cp -a $S/root/. %{buildroot}/

%files
/$P/*
EOF
rpmbuild -bb --define "_topdir $S/rpmbuild" --define '__os_install_post %{nil}' "$S/standin.spec" >"$S/rpmbuild.log" 2>&1 \
  || { cat "$S/rpmbuild.log" >&2; exit 1; }
ls "$S"/rpmbuild/RPMS/aarch64/qcom-x1e-firmware-extracted-x1e80100-microsoft-denali-*.rpm
