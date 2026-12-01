#!/usr/bin/bash
# Step 4: build the sp11-surface-support RPM: the unit that runs Fedora's qcom-firmware-extract and the links that
# give its DSP firmware the names the Denali tree requests, ooaklee FullIO v19c audio files, Wi-Fi board data,
# Wi-Fi address rule, Bluetooth address service, kernel-install boot policy plugin, dracut policy, the stock-kernel
# repository override, the first-boot finalizer and, for the 5G SKU's modem, the ModemManager rule and the GNSS feed
# for GeoClue.
. "$(dirname "$0")/lib.sh"
require_cmd gcc python3 xz rpm2cpio cpio rpmbuild grub2-mkfont
load_hardware

# Bump with every change to the payload: the files this script installs from payload/, the spec template and the
# sp11.conf values rendered into sp11.env. `dnf upgrade` acts on the version alone, so the guard below refuses to
# rebuild the same version from other inputs.
VERSION="4.2"

# What the payload is built from, apart from this unit's identity (device-bound by design): every
# file directly under payload/ except the ISO templates and the kernel config fragment, the spec, the font's cell
# helper, and the sp11.conf values that reach sp11.env, the UCM matcher and microphone gain, the board data and the
# font. Recorded in the RPM's description.
FONT_CELL="$(dirname "$0")/grub-font-cell.py"
support_inputs() {
  printf '%s\n' "SP11_DTB=$SP11_DTB" "SP11_ARGS_INSTALLED=$SP11_ARGS_INSTALLED" \
    "SP11_ARGS_LIVE_ONLY=$SP11_ARGS_LIVE_ONLY" "GRUB_GFXMODE_VALUE=$GRUB_GFXMODE_VALUE" \
    "GRUB_TIMEOUT_VALUE=$GRUB_TIMEOUT_VALUE" "GRUB_FONT_FILE=$GRUB_FONT_FILE" "GRUB_FONT_SIZE=$GRUB_FONT_SIZE" \
    "GRUB_FONT_NAME=$GRUB_FONT_NAME" "UCM_SP11_REGEX=$UCM_SP11_REGEX" "WIFI_BOARD_ENTRY=$WIFI_BOARD_ENTRY" \
    "AUDIO_RELEASE_TAG=$AUDIO_RELEASE_TAG" "UCM_MIC_GAIN=$UCM_MIC_GAIN" "BT_HELPER_SHA256=$BT_HELPER_SHA256" \
    "SECUREBOOT_ESP_DIR=$SECUREBOOT_ESP_DIR" \
    | inputs_sha256 "$SPEC_DIR/sp11-surface-support.spec.in" "$FONT_CELL" \
        $(find "$PAYLOAD_DIR" -maxdepth 1 -type f ! -name '*.in' ! -name "$KERNEL_CONFIG_FRAGMENT" | sort)
}
INPUTS=$(support_inputs)

CACHED=$(rpm_of sp11-surface-support)
if [ -n "$CACHED" ]; then
  # The dist tag counts as well: switching FEDORA_RELEASE must not reuse the other release's package, whose
  # board.bin comes from that release's atheros-firmware and whose %{dist} names the wrong Fedora.
  case "$(rpm -qp --qf '%{VERSION} %{RELEASE}' "$CACHED" 2>/dev/null)" in
    "$VERSION "*".fc$FEDORA_RELEASE")
      recorded=$(rpm -qp --qf '%{DESCRIPTION}' "$CACHED" 2>/dev/null | sed -n 's/^Inputs: //p' | head -1 || true)
      if [ -n "$recorded" ] && [ "$recorded" != "$INPUTS" ]; then
        die "the support payload changed since $(basename "$CACHED") was built, but VERSION is still $VERSION: bump VERSION in scripts/30-build-support-rpm.sh (dnf ignores a same-version rebuild)"
      fi
      [ -n "$recorded" ] || warn "cached $(basename "$CACHED") was built before the inputs guard; a changed payload at version $VERSION goes unnoticed until the next bump"
      if [ "${FORCE:-0}" != 1 ]; then log "support RPM already built: $CACHED (FORCE=1 to rebuild)"; exit 0; fi ;;
    *) log "cached $(basename "$CACHED") is not version $VERSION for Fedora $FEDORA_RELEASE; rebuilding" ;;
  esac
fi

SDIR="$BUILD_DIR/support"; STAGE="$SDIR/stage"
rm -rf "$STAGE"; mkdir -p "$STAGE"

## 1. Qualcomm platform firmware: Fedora's qcom-firmware-extract copies it from the Windows partition into
##    /usr/lib/firmware/updates/qcom/x1e80100/microsoft/Denali/, xz-compressed under Windows' names. The Denali tree
##    requests the DSPs' device-tree images as adsp_dtb.mbn and cdsp_dtb.mbn, so two links give them those names.
##    A unit runs the tool at a start while the firmware is missing.
FWU="$STAGE/usr/lib/firmware/updates/qcom/x1e80100/microsoft/Denali"; install -d "$FWU"
ln -s adsp_dtbs.elf.xz "$FWU/adsp_dtb.mbn.xz"
ln -s cdsp_dtbs.elf.xz "$FWU/cdsp_dtb.mbn.xz"
install -D -m 0644 "$PAYLOAD_DIR/sp11-firmware-extract.service" "$STAGE/usr/lib/systemd/system/sp11-firmware-extract.service"
install -d "$STAGE/usr/lib/systemd/system/multi-user.target.wants"
ln -sf ../sp11-firmware-extract.service "$STAGE/usr/lib/systemd/system/multi-user.target.wants/sp11-firmware-extract.service"

## 2. Audio: FullIO v19c topology + UCM (regex corrected for the 5G SKU and validated against this machine; the
##    internal microphone gain, which v19c leaves at the 0 dB reset value, set from UCM_MIC_GAIN)
AUDIO_DIR="$CACHE_DIR/$AUDIO_RELEASE_TAG"
( cd "$AUDIO_DIR" && sha256sum -c --quiet SHA256SUMS ) || die "audio release checksum failure"
install -D -m 0644 "$AUDIO_DIR/X1E80100-Microsoft-Surface-Pro-11-tplg.bin" "$STAGE/usr/lib/firmware/qcom/x1e80100/X1E80100-Microsoft-Surface-Pro-11-tplg.bin"
install -D -m 0644 "$AUDIO_DIR/MICROSOFT-Surface-Pro-11in.conf" "$STAGE/usr/share/alsa/ucm2/Qualcomm/x1e80100/MICROSOFT-Surface-Pro-11in.conf"
install -D -m 0644 "$AUDIO_DIR/SP11-HiFi.conf" "$STAGE/usr/share/alsa/ucm2/Qualcomm/x1e80100/SP11-HiFi.conf"
UCM_OUT="$STAGE/usr/share/sp11/ucm/x1e80100.conf"; install -d "$(dirname "$UCM_OUT")"
grep -q 'Regex "Microsoft Corporation.\*Surface.\*Microsoft Surface Pro, 11th Edition"' "$AUDIO_DIR/x1e80100.conf" \
  || die "unexpected SP11 matcher in $AUDIO_DIR/x1e80100.conf; review UCM_SP11_REGEX handling"
sed "s|Regex \"Microsoft Corporation\.\*Surface\.\*Microsoft Surface Pro, 11th Edition\"|Regex \"$UCM_SP11_REGEX\"|" \
  "$AUDIO_DIR/x1e80100.conf" > "$UCM_OUT"
grep -qF "Regex \"$UCM_SP11_REGEX\"" "$UCM_OUT" || die "UCM regex substitution failed"
printf '%s\n' "$SP11_UCM_DMI_INFO" | grep -Eq "$UCM_SP11_REGEX" || die "UCM regex does not match this device: $SP11_UCM_DMI_INFO"
log "UCM matcher validated against '$SP11_UCM_DMI_INFO'"
# v19c's Mic device enables the TX decimators without setting 'TX_DEC0/1 Volume', so the array captured at the
# 0 dB reset value (speech around -60 dBFS). Insert UCM_MIC_GAIN into the staged copy right after the route: the
# kernel applies the cached value when the decimator powers up, the pattern of upstream's DMIC sequences. The
# guards refuse a release whose Mic device changed shape or sets the gain itself.
HIFI_OUT="$STAGE/usr/share/alsa/ucm2/Qualcomm/x1e80100/SP11-HiFi.conf"
[[ $UCM_MIC_GAIN =~ ^[0-9]+$ ]] && [ "$UCM_MIC_GAIN" -ge 84 ] && [ "$UCM_MIC_GAIN" -le 124 ] \
  || die "UCM_MIC_GAIN must be an integer 84..124 (1 dB steps, 84 = 0 dB): '$UCM_MIC_GAIN'"
MIC_ANCHOR="cset \"name='TX_AIF1_CAP Mixer DEC1' 1\""
[ "$(grep -cF "$MIC_ANCHOR" "$HIFI_OUT")" = 1 ] \
  || die "unexpected Mic route in $AUDIO_DIR/SP11-HiFi.conf; review UCM_MIC_GAIN handling"
! grep -q "TX_DEC[0-9] Volume" "$HIFI_OUT" \
  || die "$AUDIO_DIR/SP11-HiFi.conf sets a TX decimator gain itself; review UCM_MIC_GAIN handling"
MIC_INDENT=$(grep -F "$MIC_ANCHOR" "$HIFI_OUT" | sed 's/[^[:space:]].*//')
printf '%s\n' "${MIC_INDENT}# SP11 build: decimator gain from UCM_MIC_GAIN in sp11.conf (v19c left the 0 dB reset value)" \
  "${MIC_INDENT}cset \"name='TX_DEC0 Volume' $UCM_MIC_GAIN\"" \
  "${MIC_INDENT}cset \"name='TX_DEC1 Volume' $UCM_MIC_GAIN\"" > "$SDIR/mic-gain.ucm"
sed -i "/$MIC_ANCHOR/r $SDIR/mic-gain.ucm" "$HIFI_OUT"
for d in 0 1; do
  grep -qE "^[[:space:]]*cset \"name='TX_DEC$d Volume' $UCM_MIC_GAIN\"\$" "$HIFI_OUT" \
    || die "UCM mic gain insertion failed for TX_DEC$d"
done
log "UCM mic gain: TX_DEC0/1 Volume $UCM_MIC_GAIN ($((UCM_MIC_GAIN - 84)) dB)"
# The LPASS core clock votes the speakers' SoundWire bus needs across its clock stops (docs/hardware.md, Audio).
install -D -m 0644 "$PAYLOAD_DIR/78-sp11-speakers.rules" "$STAGE/usr/lib/udev/rules.d/78-sp11-speakers.rules"

## 3. Wi-Fi: WCN7850 board.bin fallback extracted from linux-firmware's board-2.bin
WIFI_TMP="$SDIR/wifi"; rm -rf "$WIFI_TMP"; mkdir -p "$WIFI_TMP/x"
RPM_AF=$(ls -t "$CACHE_DIR/wifi/f$FEDORA_RELEASE"/atheros-firmware-*.rpm 2>/dev/null | head -1 || true)
[ -n "$RPM_AF" ] || die "atheros-firmware RPM missing (run scripts/10-fetch-sources.sh)"
rpm2cpio "$RPM_AF" | cpio -i --quiet --to-stdout ./usr/lib/firmware/ath12k/WCN7850/hw2.0/board-2.bin.xz \
  | xz -d > "$WIFI_TMP/board-2.bin" || die "cannot extract board-2.bin.xz from $(basename "$RPM_AF")"
( cd "$WIFI_TMP/x" && python3 "$CACHE_DIR/ath12k-bdencoder" --extract "$WIFI_TMP/board-2.bin" >/dev/null 2>&1 ) \
  || die "ath12k-bdencoder extraction failed"
[ -s "$WIFI_TMP/x/$WIFI_BOARD_ENTRY.bin" ] || die "board entry '$WIFI_BOARD_ENTRY' not found in board-2.bin"
install -D -m 0644 "$WIFI_TMP/x/$WIFI_BOARD_ENTRY.bin" "$STAGE/usr/lib/firmware/ath12k/WCN7850/hw2.0/board.bin"
log "Wi-Fi board.bin: $WIFI_BOARD_ENTRY ($(stat -c %s "$STAGE/usr/lib/firmware/ath12k/WCN7850/hw2.0/board.bin") bytes)"
# The interface's address: the chip reports a placeholder that changes at every start, and udev gives the interface
# the address Windows uses (docs/hardware.md, Wi-Fi address).
install -D -m 0755 "$PAYLOAD_DIR/sp11-wifi-apply" "$STAGE/usr/libexec/sp11/sp11-wifi-apply"
install -D -m 0644 "$PAYLOAD_DIR/99-sp11-wifi-address.rules" "$STAGE/usr/lib/udev/rules.d/99-sp11-wifi-address.rules"

## 4. Bluetooth public address (raw HCI management helper + udev-triggered service)
verify_sha256 "$CACHE_DIR/sp11-bt-set-addr.c" "$BT_HELPER_SHA256"
# Upstream copies the printed octets into the MGMT payload in string order, but bdaddr_t is little-endian
# (byte 0 = last printed octet), so the unpatched helper sets the address byte-reversed.
# The bonds transferred from Windows are tied to the real address, so store the octets reversed.
BT_SRC="$SDIR/sp11-bt-set-addr.c"; cp "$CACHE_DIR/sp11-bt-set-addr.c" "$BT_SRC"
sed -i 's/^\t\tout\[i\] = (uint8_t)val;$/\t\tout[5 - i] = (uint8_t)val; \/* bdaddr_t is little-endian *\//' "$BT_SRC"
grep -q 'out\[5 - i\] = (uint8_t)val;' "$BT_SRC" || die "bdaddr byte-order patch did not apply to sp11-bt-set-addr.c"
install -d "$STAGE/usr/libexec/sp11"
gcc -O2 -Wall -Wextra -o "$STAGE/usr/libexec/sp11/sp11-bt-set-addr" "$BT_SRC" || die "sp11-bt-set-addr failed to compile"
install -m 0755 "$PAYLOAD_DIR/sp11-bt-apply" "$STAGE/usr/libexec/sp11/sp11-bt-apply"
install -D -m 0644 "$PAYLOAD_DIR/sp11-bluetooth-address@.service" "$STAGE/usr/lib/systemd/system/sp11-bluetooth-address@.service"
install -D -m 0644 "$PAYLOAD_DIR/99-sp11-bluetooth-address.rules" "$STAGE/usr/lib/udev/rules.d/99-sp11-bluetooth-address.rules"
install -d -m 0755 "$STAGE/etc/sp11"

## 5. GRUB console font: gfxterm draws with a fixed-size PF2, and Fedora's stock unicode.pf2 (8x16 ASCII
##    cell) is unreadable on the 2880x1920 panel. A large font is what lets GRUB run at the native mode.
##    DejaVu is Bitstream-Vera licensed: a derived font must not carry "Bitstream" or "Vera" in its name.
FONT_TTF=$(ls /usr/share/fonts/*/DejaVuSansMono.ttf 2>/dev/null | head -1 || true)
[ -n "$FONT_TTF" ] || die "DejaVuSansMono.ttf not found; run scripts/00-setup-host.sh (dejavu-sans-mono-fonts)"
FONT_OUT="$STAGE/usr/share/sp11/fonts/$GRUB_FONT_FILE"; install -d "$(dirname "$FONT_OUT")"
# gfxterm's cell is as high as the font's tallest glyph, with the baseline at the font's ascent. grub2-mkfont takes
# ascent and descent from the whole face's extremes, which puts the baseline below the cell's line box (at size 40
# the underscore was not drawn and the descenders were cut). The first run yields the cell, the second is built
# with the ascent and descent that fit it; the check refuses a font whose menu glyphs leave the cell.
mkfont() { grub2-mkfont -s "$GRUB_FONT_SIZE" -n "$GRUB_FONT_NAME" "$@" "$FONT_TTF" || die "grub2-mkfont failed on $FONT_TTF"; }
mkfont -o "$SDIR/font-probe.pf2"
FONT_METRICS=$(python3 -I "$FONT_CELL" metrics "$SDIR/font-probe.pf2") || die "cannot read the cell of $GRUB_FONT_FILE"
read -r FONT_ASCENT FONT_DESCENT <<<"$FONT_METRICS"
mkfont --asce "$FONT_ASCENT" --desc "$FONT_DESCENT" -o "$FONT_OUT"
[ -s "$FONT_OUT" ] || die "grub2-mkfont produced an empty $GRUB_FONT_FILE"
FONT_CELL_SIZE=$(python3 -I "$FONT_CELL" check "$FONT_OUT") || die "$GRUB_FONT_FILE does not fit gfxterm's cell"
chmod 0644 "$FONT_OUT"
log "GRUB console font: $GRUB_FONT_FILE, size $GRUB_FONT_SIZE from ${FONT_TTF##*/}, cell $FONT_CELL_SIZE px, ascent $FONT_ASCENT, descent $FONT_DESCENT ($(du -h "$FONT_OUT" | cut -f1))"

## 6. Boot policy: kernel-install plugin, first-boot finalizer, dracut policy, UCM apply helper
install -m 0755 "$PAYLOAD_DIR/sp11-ucm-apply" "$STAGE/usr/libexec/sp11/sp11-ucm-apply"
install -m 0755 "$PAYLOAD_DIR/sp11-grub-modules" "$STAGE/usr/libexec/sp11/sp11-grub-modules"
install -m 0755 "$PAYLOAD_DIR/sp11-grub-defaults" "$STAGE/usr/libexec/sp11/sp11-grub-defaults"
# Fedora's stock kernels lack the SP11 patch set: no configured repository may offer them (local SP11 kernel RPMs stay
# installable, which a global excludepkgs would block too), but for the SP11 kernel's own Copr projects (3.24).
install -D -m 0644 "$PAYLOAD_DIR/90-sp11-kernel.repo" "$STAGE/usr/share/dnf5/repos.override.d/90-sp11-kernel.repo"
install -D -m 0644 "$PAYLOAD_DIR/91-sp11-kernel-copr.repo" "$STAGE/usr/share/dnf5/repos.override.d/91-sp11-kernel-copr.repo"
install -D -m 0755 "$PAYLOAD_DIR/29_sp11_windows" "$STAGE/etc/grub.d/29_sp11_windows"
install -m 0755 "$PAYLOAD_DIR/sp11-first-boot" "$STAGE/usr/libexec/sp11/sp11-first-boot"
install -m 0755 "$PAYLOAD_DIR/sp11-bt-import-pairings" "$STAGE/usr/libexec/sp11/sp11-bt-import-pairings"
install -m 0755 "$PAYLOAD_DIR/sp11-diag" "$STAGE/usr/libexec/sp11/sp11-diag"
# Anaconda's BTRFS bootloader fix rewrites /etc/default/grub and every boot entry's options after the
# kernel-install plugin has run; the first boot puts the policy back.
install -D -m 0644 "$PAYLOAD_DIR/sp11-first-boot.service" "$STAGE/usr/lib/systemd/system/sp11-first-boot.service"
install -d "$STAGE/usr/lib/systemd/system/multi-user.target.wants"
ln -sf ../sp11-first-boot.service "$STAGE/usr/lib/systemd/system/multi-user.target.wants/sp11-first-boot.service"
install -D -m 0755 "$PAYLOAD_DIR/15-sp11-surface.install" "$STAGE/usr/lib/kernel/install.d/15-sp11-surface.install"
# Secure Boot (docs/secure-boot.md): the tool that keeps the signed boot images' copies on the ESP and their GRUB
# entries, the tool that draws the menu shown then, the kernel-install plugin and the unit that run the first,
# and the generator whose block makes grub.cfg read those entries while Secure Boot is on. Without a signed boot
# image (scripts/25-build-secureboot-rpms.sh) none of it does anything; with Secure Boot off the menu is Fedora's.
install -m 0755 "$PAYLOAD_DIR/sp11-secureboot" "$PAYLOAD_DIR/sp11-secureboot-theme" "$STAGE/usr/libexec/sp11/"
python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' "$STAGE/usr/libexec/sp11/sp11-secureboot-theme" \
  || die "Python syntax error in sp11-secureboot-theme"
install -D -m 0755 "$PAYLOAD_DIR/96-sp11-secureboot.install" "$STAGE/usr/lib/kernel/install.d/96-sp11-secureboot.install"
install -D -m 0755 "$PAYLOAD_DIR/09_sp11_secureboot" "$STAGE/etc/grub.d/09_sp11_secureboot"
install -D -m 0644 "$PAYLOAD_DIR/sp11-secureboot.service" "$STAGE/usr/lib/systemd/system/sp11-secureboot.service"
ln -sf ../sp11-secureboot.service "$STAGE/usr/lib/systemd/system/multi-user.target.wants/sp11-secureboot.service"
install -D -m 0644 "$PAYLOAD_DIR/sp11-tpm2-setup-early.conf" \
  "$STAGE/usr/lib/systemd/system/systemd-tpm2-setup-early.service.d/sp11-initrd-only.conf"
install -D -m 0644 "$PAYLOAD_DIR/sp11-pcrphase-shutdown.conf" \
  "$STAGE/usr/lib/systemd/system/systemd-pcrphase.service.d/sp11-shutdown-measurement.conf"
install -D -m 0644 "$PAYLOAD_DIR/sp11-pcrphase-final.conf" \
  "$STAGE/usr/lib/systemd/system/systemd-pcrphase-sysinit.service.d/sp11-final-measurement.conf"
install -D -m 0644 "$PAYLOAD_DIR/90-sp11.conf" "$STAGE/usr/lib/dracut/dracut.conf.d/90-sp11.conf"
install -D -m 0644 "$PAYLOAD_DIR/sp11-scmi-cpufreq.conf" "$STAGE/usr/lib/modules-load.d/sp11-scmi-cpufreq.conf"
cat > "$STAGE/etc/sp11/sp11.env" <<ENV
# Surface Pro 11 boot policy (generated by scripts/30-build-support-rpm.sh)
SP11_DTB="$SP11_DTB"
SP11_ARGS_INSTALLED="$SP11_ARGS_INSTALLED"
SP11_ARGS_LIVE_ONLY="$SP11_ARGS_LIVE_ONLY"
SP11_GRUB_GFXMODE="$GRUB_GFXMODE_VALUE"
SP11_GRUB_TIMEOUT="$GRUB_TIMEOUT_VALUE"
SP11_GRUB_FONT="/usr/share/sp11/fonts/$GRUB_FONT_FILE"
SP11_GRUB_FONT_BOOT="/boot/grub2/fonts/$GRUB_FONT_FILE"
SP11_SB_ESP_DIR="$SECUREBOOT_ESP_DIR"
ENV
# `bash -n A B C` parses only A (B and C become positional parameters): check every script on its own.
for f in "$STAGE"/usr/lib/kernel/install.d/{15-sp11-surface,96-sp11-secureboot}.install \
         "$STAGE"/usr/libexec/sp11/sp11-{first-boot,grub-modules,grub-defaults,bt-import-pairings,diag,bt-apply,wifi-apply,ucm-apply,secureboot}; do
  bash -n "$f" || die "shell syntax error in ${f#"$STAGE"}"
done
for f in 29_sp11_windows 09_sp11_secureboot; do
  sh -n "$STAGE/etc/grub.d/$f" || die "syntax error in $f"
done

## 7. The 5G SKU's modem (docs/modem.md): ModemManager kept off its QMI port, which never answers (a request queued
##    there blocks suspend; ModemManager's probe of it costs 45 s at start and at shutdown), and the GNSS feed for
##    GeoClue: the service, its socket (started by the rule when the modem appears), the sleep hook, GeoClue's
##    drop-in and the policy module that runs the feed in its own domain and lets GeoClue connect to it; and
##    ModemManager's quick suspend/resume, which keeps the modem across a sleep (the kernel keeps it powered from
##    7.2.11 revision 9). Only for the 5G SKU (the 5G device tree).
MODEM=0
if [ "$SP11_DTB" = "$SP11_DTB_5G" ]; then
  MODEM=1
  install -D -m 0644 "$PAYLOAD_DIR/77-sp11-modem.rules" "$STAGE/usr/lib/udev/rules.d/77-sp11-modem.rules"
  install -m 0755 "$PAYLOAD_DIR/sp11-gnss" "$STAGE/usr/libexec/sp11/sp11-gnss"
  install -m 0644 "$PAYLOAD_DIR/sp11-gnss.socket" "$PAYLOAD_DIR/sp11-gnss.service" "$STAGE/usr/lib/systemd/system/"
  install -D -m 0755 "$PAYLOAD_DIR/sp11-gnss-sleep" "$STAGE/usr/lib/systemd/system-sleep/sp11-gnss"
  install -D -m 0644 "$PAYLOAD_DIR/sp11-gnss-geoclue.conf" "$STAGE/etc/geoclue/conf.d/90-sp11-gnss.conf"
  install -D -m 0644 "$PAYLOAD_DIR/sp11-gnss.cil" "$STAGE/usr/share/selinux/packages/sp11-gnss.cil"
  install -D -m 0644 "$PAYLOAD_DIR/sp11-quick-suspend-resume.conf" "$STAGE/usr/lib/systemd/system/ModemManager.service.d/sp11-quick-suspend-resume.conf"
  bash -n "$STAGE/usr/lib/systemd/system-sleep/sp11-gnss" || die "shell syntax error in the sp11-gnss sleep hook"
  python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' "$STAGE/usr/libexec/sp11/sp11-gnss" \
    || die "Python syntax error in sp11-gnss"
  log "5G SKU: the modem's rule, GNSS feed and ModemManager's quick suspend/resume included"
else
  log "SKU $SP11_SKU has no modem: no modem files"
fi

## 8. RPM
log "building sp11-surface-support RPM"
RPM=$(build_rpm "$SPEC_DIR/sp11-surface-support.spec.in" sp11-surface-support "$SDIR" \
  STAGE="$STAGE" VERSION="$VERSION" SKU="$SP11_SKU" AUDIO_TAG="$AUDIO_RELEASE_TAG" INPUTS="$INPUTS" MODEM="$MODEM")
for l in adsp_dtb.mbn.xz:adsp_dtbs.elf.xz cdsp_dtb.mbn.xz:cdsp_dtbs.elf.xz; do
  rpm -qp --qf '[%{FILENAMES} -> %{FILELINKTOS}\n]' "$RPM" \
    | grep -x "/usr/lib/firmware/updates/qcom/x1e80100/microsoft/Denali/${l%%:*} -> ${l#*:}" >/dev/null \
    || die "RPM lacks the link ${l%%:*} -> ${l#*:}"
done
log "support RPM: $RPM ($(du -h "$RPM" | cut -f1))"

## 9. Prove the package applies the policy on both paths it reaches a machine by (dnf upgrade over the
##    previous version with its scriptlets, and the live-root install 50-build-iso.sh does). A policy value
##    that installs but never applies is otherwise invisible until the hardware boots.
if as_root test -d "$WORK_DIR/iso/rootfs/usr/lib/modules"; then
  "$(dirname "$0")/35-verify-support-rpm.sh" || die "35-verify-support-rpm.sh failed for $RPM"
else
  warn "no extracted live root yet, so the RPM was not verified; run scripts/35-verify-support-rpm.sh after scripts/50-build-iso.sh"
fi
