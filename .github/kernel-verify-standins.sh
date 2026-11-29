#!/usr/bin/bash
# Stand-ins for the tested unit's data, for the kernel workflow's verify job (.github/workflows/kernel.yml), which
# builds the support RPM (step 30) and runs steps 36 and 26 on a checkout without any unit's data:
#   - build/hardware.env with the 5G OLED model's own values (README.md, Status and scope) and placeholders for the
#     two per-unit ones, the Bluetooth address and the firmware version;
#   - a Windows DriverStore whose six firmware files are placeholder ELF images: step 30 takes them by name, and
#     steps 36 and 26 never start a DSP or the GPU.
# Prints the stand-in WINDOWS_ROOT. Refuses a hardware.env without this script's mark: that one belongs to a unit.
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
W="$ROOT/build/work/standin-windows"
FR="$W/Windows/System32/DriverStore/FileRepository/sp11-standin"
mkdir -p "$FR"
for f in qcadsp8380.mbn adsp_dtbs.elf qccdsp8380.mbn cdsp_dtbs.elf qcdxkmsuc8380.mbn qcvss8380.mbn; do
  install -m 0644 /usr/bin/true "$FR/$f"
done
printf '%s\n' "$W"
