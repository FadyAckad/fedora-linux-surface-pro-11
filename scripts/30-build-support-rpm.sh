#!/usr/bin/bash
# Step 4: build the sp11-surface-support RPM: the unit that runs Fedora's qcom-firmware-extract and the links that
# give its DSP firmware the names the Denali tree requests, the UCM profile for Fedora's audio topology, Wi-Fi board
# data, Wi-Fi address rule, Bluetooth address service, kernel-install boot policy plugin, dracut policy, the
# stock-kernel repository override and the first-boot finalizer; and from the same spec sp11-surface-modem, the
# package for the model with 5G: the device tree with the modem, the ModemManager rule and the GNSS feed for GeoClue.
# Both packages come out of every build, whatever the SKU of the unit it runs for.
. "$(dirname "$0")/lib.sh"
require_cmd python3 xz rpm2cpio cpio rpmbuild grub2-mkfont
load_hardware

# Bump with every change to the payload: the files this script installs from payload/, the spec template and the
# sp11.conf values rendered into sp11.env. `dnf upgrade` acts on the version alone, so the guard below refuses to
# rebuild the same version from other inputs.
VERSION="4.5"

# What the payload is built from, apart from this unit's identity (device-bound by design): every
# file directly under payload/ except the ISO templates and the kernel config fragment, the spec, the font's cell
# helper, and the sp11.conf values that reach sp11.env, the UCM matcher, the audio topology, the board data and the
# font. Recorded in the RPM's description.
FONT_CELL="$(dirname "$0")/grub-font-cell.py"
support_inputs() {
  printf '%s\n' "SP11_DTB_OLED=$SP11_DTB_OLED" "SP11_DTB_5G=$SP11_DTB_5G" "SP11_ARGS_INSTALLED=$SP11_ARGS_INSTALLED" \
    "SP11_ARGS_LIVE_ONLY=$SP11_ARGS_LIVE_ONLY" "GRUB_GFXMODE_VALUE=$GRUB_GFXMODE_VALUE" \
    "GRUB_TIMEOUT_VALUE=$GRUB_TIMEOUT_VALUE" "GRUB_FONT_FILE=$GRUB_FONT_FILE" "GRUB_FONT_SIZE=$GRUB_FONT_SIZE" \
    "GRUB_FONT_NAME=$GRUB_FONT_NAME" "UCM_SP11_REGEX=$UCM_SP11_REGEX" "WIFI_BOARD_ENTRY=$WIFI_BOARD_ENTRY" \
    "AUDIO_TOPOLOGY_SHA256=$AUDIO_TOPOLOGY_SHA256" "SECUREBOOT_ESP_DIR=$SECUREBOOT_ESP_DIR" \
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

## 2. Audio: upstream's Surface Pro 11 UCM profile for Fedora's topology, with the amplifier gain held at mainline's
##    limit (Fedora's topology has no speaker protection, the SP11 kernel no limit), the matcher that selects it,
##    validated against this machine, and the topology itself for a system whose qcom-firmware predates it
##    (sp11-ucm-apply; docs/hardware.md, Audio).
for f in SP11 SP11-HiFi SP11-SpeakerSeq SP11-DefaultEnableSeq; do
  install -D -m 0644 "$PAYLOAD_DIR/sp11-ucm-$f.conf" "$STAGE/usr/share/alsa/ucm2/Qualcomm/x1e80100/$f.conf"
done
UCM_OUT="$STAGE/usr/share/sp11/ucm/x1e80100.conf"
install -D -m 0644 "$PAYLOAD_DIR/sp11-ucm-matcher.conf" "$UCM_OUT"
grep -qF "Regex \"$UCM_SP11_REGEX\"" "$UCM_OUT" || die "payload/sp11-ucm-matcher.conf does not carry UCM_SP11_REGEX"
printf '%s\n' "$SP11_UCM_DMI_INFO" | grep -Eq "$UCM_SP11_REGEX" || die "UCM regex does not match this device: $SP11_UCM_DMI_INFO"
log "UCM matcher validated against '$SP11_UCM_DMI_INFO'"
# xz as Fedora's linux-firmware packs it (the kernel's decompressor takes CRC32 only), which gives the package's
# file byte for byte.
verify_sha256 "$CACHE_DIR/$AUDIO_TOPOLOGY_FILE" "$AUDIO_TOPOLOGY_SHA256"
install -d "$STAGE/usr/share/sp11/audio"
xz --check=crc32 -c "$CACHE_DIR/$AUDIO_TOPOLOGY_FILE" > "$STAGE/usr/share/sp11/audio/$AUDIO_TOPOLOGY_FILE.xz" \
  || die "cannot compress $AUDIO_TOPOLOGY_FILE"
# The speakers' correction filter, which Fedora's topology lacks: PipeWire runs it inside the speakers' sink.
install -D -m 0644 "$PAYLOAD_DIR/sp11-wireplumber-speakers.conf" \
  "$STAGE/usr/share/wireplumber/wireplumber.conf.d/51-sp11-speakers.conf"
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

## 4. Bluetooth public address: the helper that sends the kernel's management command once the controller's setup
##    has ended, and the udev-triggered service that calls it with the address (docs/hardware.md, Bluetooth address)
install -d "$STAGE/usr/libexec/sp11"
install -m 0755 "$PAYLOAD_DIR/sp11-bt-set-addr" "$PAYLOAD_DIR/sp11-bt-apply" "$STAGE/usr/libexec/sp11/"
python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' "$STAGE/usr/libexec/sp11/sp11-bt-set-addr" \
  || die "Python syntax error in sp11-bt-set-addr"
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
SP11_DTB="$SP11_DTB_OLED"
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

## 7. The modem of the model with 5G, the files of sp11-surface-modem (docs/modem.md): the file that selects the
##    device tree with the modem (sp11-grub-defaults reads it after sp11.env); ModemManager kept off the modem's QMI
##    port, which never answers (a request queued there blocks suspend; ModemManager's probe of it costs 45 s at
##    start and at shutdown), and the GNSS feed for GeoClue: the service, its socket (started by the rule when the
##    modem appears), the sleep hook, GeoClue's drop-in and the policy module that runs the feed in its own domain
##    and lets GeoClue connect to it; and ModemManager's quick suspend/resume, which keeps the modem across a sleep
##    (the kernel keeps it powered from 7.2.11 revision 9).
cat > "$STAGE/etc/sp11/sp11-modem.env" <<ENV
# Surface Pro 11 with 5G: the device tree that carries the modem (generated by scripts/30-build-support-rpm.sh)
SP11_DTB="$SP11_DTB_5G"
ENV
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

## 8. RPM
log "building the sp11-surface-support and sp11-surface-modem RPMs"
rm -f "$RPM_DIR"/sp11-surface-modem-[0-9]*.rpm
RPM=$(build_rpm "$SPEC_DIR/sp11-surface-support.spec.in" sp11-surface-support "$SDIR" \
  STAGE="$STAGE" VERSION="$VERSION" INPUTS="$INPUTS")
MODEM_RPM=$(rpm_of sp11-surface-modem)
[ -n "$MODEM_RPM" ] || die "the build produced no sp11-surface-modem RPM"
for l in adsp_dtb.mbn.xz:adsp_dtbs.elf.xz cdsp_dtb.mbn.xz:cdsp_dtbs.elf.xz; do
  rpm -qp --qf '[%{FILENAMES} -> %{FILELINKTOS}\n]' "$RPM" \
    | grep -x "/usr/lib/firmware/updates/qcom/x1e80100/microsoft/Denali/${l%%:*} -> ${l#*:}" >/dev/null \
    || die "RPM lacks the link ${l%%:*} -> ${l#*:}"
done
# The split: the modem's files are in sp11-surface-modem alone, which needs this build's sp11-surface-support.
if rpm -qpl "$RPM" | grep -E 'modem|gnss' >/dev/null; then die "$(basename "$RPM") carries a file of the modem"; fi
if rpm -qpl "$MODEM_RPM" | grep -vE 'modem|gnss|ModemManager' >/dev/null; then
  die "$(basename "$MODEM_RPM") carries a file that is not the modem's"
fi
rpm -qpR "$MODEM_RPM" | grep -x "sp11-surface-support = $(rpm -qp --qf '%{VERSION}-%{RELEASE}' "$RPM")" >/dev/null \
  || die "$(basename "$MODEM_RPM") does not require this build's sp11-surface-support"
log "support RPM: $RPM ($(du -h "$RPM" | cut -f1)); for the model with 5G also $MODEM_RPM ($(du -h "$MODEM_RPM" | cut -f1))"

## 9. Prove the package applies the policy on both paths it reaches a machine by (dnf upgrade over the
##    previous version with its scriptlets, and the live-root install 50-build-iso.sh does). A policy value
##    that installs but never applies is otherwise invisible until the hardware boots.
if as_root test -d "$WORK_DIR/iso/rootfs/usr/lib/modules"; then
  "$(dirname "$0")/35-verify-support-rpm.sh" || die "35-verify-support-rpm.sh failed for $RPM"
else
  warn "no extracted live root yet, so the RPM was not verified; run scripts/35-verify-support-rpm.sh after scripts/50-build-iso.sh"
fi
