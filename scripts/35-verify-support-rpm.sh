#!/usr/bin/bash
# Step 35: prove the freshly built sp11-surface-support RPM actually applies the boot policy from sp11.conf,
# on both paths it reaches a machine by:
#   update — `rpm -U` over the version the live root carries with its scriptlets running, as `dnf upgrade`
#            does on the installed system; after step 50 that is the RPM under test itself, and the install is
#            then a reinstall (--replacepkgs), which runs the same %posttrans and triggers. This is the path that
#            silently did nothing until the %posttrans learned to run sp11-grub-defaults: bumping a policy value
#            in sp11.conf rebuilt grub.cfg from the *previous* /etc/default/grub, so the new policy never reached
#            the machine. SUPPORT_PREVIOUS_RPM=<rpm> installs that version (with scriptlets) first, for a real
#            upgrade from the last handed-over build.
#   live   — `rpm -U --noscripts` plus the explicit helper runs, what 50-build-iso.sh does (plus sp11-grub-modules,
#            which step 50 leaves to the installed system's Windows generator).
# The unit of hardware.env decides the set under test: sp11-surface-support alone or with its add-on,
# sp11-surface-modem for the SKU with 5G, sp11-surface-lcd for the LCD model. On the update path the unit's add-on
# then goes, the other comes and goes, and the unit's comes back, so every set and every change between them is
# checked in every run.
# Both run in an overlay of the extracted live root, so the cached root is never modified. grub2 tooling
# needs a real filesystem at /boot (an ext4 loop; mkfs.ext4 comes from the root, the host has no e2fsprogs)
# and a grub2-probe/grub2-mkrelpath stub for the overlay root, which the real ones cannot canonicalise.
. "$(dirname "$0")/lib.sh"
require_cmd rpm rpmbuild createrepo_c losetup findmnt
load_hardware

SRPM=$(rpm_of sp11-surface-support)
[ -n "$SRPM" ] || die "no sp11-surface-support RPM in $RPM_DIR (run scripts/30-build-support-rpm.sh)"
declare -A ADDON_RPM
for n in sp11-surface-modem sp11-surface-lcd; do
  ADDON_RPM[$n]=$(rpm_of "$n")
  [ -n "${ADDON_RPM[$n]}" ] || die "no $n RPM in $RPM_DIR (run scripts/30-build-support-rpm.sh)"
done
UNIT_ADDON=$(support_addon)
# The set under test as the chroot sees it.
SET=("/tmp/${SRPM##*/}"); [ -z "$UNIT_ADDON" ] || SET+=("/tmp/${ADDON_RPM[$UNIT_ADDON]##*/}")
BASE="$WORK_DIR/iso/rootfs"
as_root test -d "$BASE/usr/lib/modules" \
  || die "no extracted live root at $BASE (run scripts/50-build-iso.sh first, then rerun this step)"
as_root rpm --root "$BASE" -q sp11-surface-support >/dev/null 2>&1 \
  || die "$BASE carries no sp11-surface-support to upgrade from"

T="$WORK_DIR/verify-support"; M="$T/merged"; LOOP=""
fail=0
check() { if "$@" >/dev/null 2>&1; then log "  ok: $*"; else warn "  FAIL: $*"; fail=1; fi; }

teardown() {
  for m in dev proc sys; do as_root umount -R "$M/$m" 2>/dev/null || true; done
  as_root umount "$M/boot" 2>/dev/null || true
  [ -n "$LOOP" ] && as_root losetup -d "$LOOP" 2>/dev/null; LOOP=""
  as_root umount "$M" 2>/dev/null || true
  # Never rm through a mount that refused to go away.
  if [ -z "$(mounts_under "$T")" ]; then as_root rm -rf --one-file-system "$T"; else
    warn "mounts left under $T: $(mounts_under "$T" | tr '\n' ' ')"; fi
}
trap teardown EXIT

setup() {  # fresh overlay of the live root with a real ext4 /boot and the grub2 stubs
  teardown; trap teardown EXIT
  as_root mkdir -p "$T"/upper "$T"/work "$M"
  as_root mount -t overlay overlay -o "lowerdir=$BASE,upperdir=$T/upper,workdir=$T/work" "$M"
  for m in dev proc sys; do as_root mount --rbind "/$m" "$M/$m"; as_root mount --make-rslave "$M/$m"; done
  as_root truncate -s 200M "$M/boot.img"
  as_root chroot "$M" /usr/sbin/mkfs.ext4 -q -F /boot.img || die "mkfs.ext4 in the chroot failed"
  as_root cp -a "$M/boot" "$M/boot.orig"
  LOOP=$(as_root losetup -f --show "$T/upper/boot.img") || die "losetup failed"
  as_root mount "$LOOP" "$M/boot"
  as_root cp -a "$M/boot.orig/." "$M/boot/"
  # The real grub2-probe serves the ext4 /boot (that is the path GRUB_FONT names); only the overlay root,
  # which it cannot canonicalise, falls through to canned answers.
  for b in grub2-probe grub2-mkrelpath; do as_root mv "$M/usr/bin/$b" "$M/usr/bin/$b.real"; done
  as_root tee "$M/usr/bin/grub2-probe" >/dev/null <<'STUB'
#!/usr/bin/bash
out=$(/usr/bin/grub2-probe.real "$@" 2>/dev/null) && { printf '%s\n' "$out"; exit 0; }
t=""; for a in "$@"; do case "$a" in --target=*) t=${a#--target=} ;; esac; done
case "$t" in
  device) echo /dev/sda3 ;; fs) echo ext2 ;; partmap) echo gpt ;;
  fs_uuid) echo 11111111-2222-3333-4444-555555555555 ;;
  drive|compatibility_hint) echo '(hd0,gpt3)' ;; *) : ;;
esac
exit 0
STUB
  as_root tee "$M/usr/bin/grub2-mkrelpath" >/dev/null <<'STUB'
#!/usr/bin/bash
out=$(/usr/bin/grub2-mkrelpath.real "$@" 2>/dev/null) && { printf '%s\n' "$out"; exit 0; }
p=${1:-/}; printf '%s\n' "${p#/boot}"
STUB
  as_root chmod 0755 "$M/usr/bin/grub2-probe" "$M/usr/bin/grub2-mkrelpath"
  as_root cp "$SRPM" "${ADDON_RPM[@]}" "$M/tmp/"
}

# The GRUB policy values (mode, terminal, timeout, font, os-prober; the device tree is assert_addon's) have to arrive
# in /etc/default/grub and, on the update path, through grub2-mkconfig in the generated menu (the live root has no
# menu; the installer writes it). Asserting both ends is what catches a policy change that installs but never applies.
assert_policy() {
  local what=$1 cfg="$M/etc/default/grub" menu="$M/boot/grub2/grub.cfg"
  log "$what: /etc/default/grub and the generated menu"
  check as_root grep -qx "GRUB_GFXMODE=$GRUB_GFXMODE_VALUE" "$cfg"
  check as_root grep -qx 'GRUB_TERMINAL_OUTPUT="gfxterm"' "$cfg"
  check as_root grep -qx "GRUB_TIMEOUT=$GRUB_TIMEOUT_VALUE" "$cfg"
  check as_root grep -qx "GRUB_FONT=\"/boot/grub2/fonts/$GRUB_FONT_FILE\"" "$cfg"
  check as_root grep -qx 'GRUB_DISABLE_OS_PROBER=true' "$cfg"
  check as_root cmp -s "$M/usr/share/sp11/fonts/$GRUB_FONT_FILE" "$M/boot/grub2/fonts/$GRUB_FONT_FILE"
  if [ "$what" = update ]; then
    check as_root grep -qx "  set gfxmode=$GRUB_GFXMODE_VALUE" "$menu"
    check as_root grep -qx "if loadfont /grub2/fonts/$GRUB_FONT_FILE ; then" "$menu"
    check as_root grep -qx "  set timeout=$GRUB_TIMEOUT_VALUE" "$menu"
    # The block of 09_sp11_secureboot, which reads the signed boot entries only while GRUB is locked down,
    # ahead of Fedora's own entries; and the menu as a whole still parses.
    check as_root grep -qxF 'if [ "${lockdown}" = "y" -a -f ${config_directory}/sp11-secureboot.cfg ]; then' "$menu"
    check as_root sh -c "[ \"\$(grep -n 'sp11-secureboot.cfg' '$menu' | head -n 1 | cut -d: -f1)\" -lt \"\$(grep -n '^blscfg\$' '$menu' | head -n 1 | cut -d: -f1)\" ]"
    check as_root chroot "$M" /usr/bin/grub2-script-check /boot/grub2/grub.cfg
  fi
}

# The UCM profile for Fedora's topology on both paths: the package's matcher is the selector, the two sequences hold
# the amplifier gain at mainline's limit and the profile names no hardware volume (the speakers have no other
# protection: docs/hardware.md, Audio), and Fedora's topology is there (the live root's qcom-firmware predates it,
# so sp11-ucm-apply placed the package's copy).
assert_ucm() {
  local what=$1 u="$M/usr/share/alsa/ucm2/Qualcomm/x1e80100" t=X1E80100-Microsoft-Surface-Pro-11-tplg.bin f
  log "$what: UCM profile and audio topology"
  check as_root cmp "$M/usr/share/sp11/ucm/x1e80100.conf" "$M/usr/share/alsa/ucm2/conf.d/x1e80100/x1e80100.conf"
  for f in SP11-SpeakerSeq SP11-DefaultEnableSeq; do
    check as_root sh -c "[ \"\$(grep -c \"PA Volume' 6\\\"\" '$u/$f.conf')\" = 2 ]"
  done
  check as_root sh -c "! grep -hE \"PA Volume' ([7-9]|[1-9][0-9])\" '$u'/SP11*.conf"
  check as_root sh -c "! grep -q PlaybackMixer '$u/SP11-HiFi.conf'"
  check as_root cmp "$M/usr/share/sp11/audio/$t.xz" "$M/usr/lib/firmware/qcom/x1e80100/$t.xz"
  check as_root sh -c "[ \"\$(xz -dc '$M/usr/lib/firmware/qcom/x1e80100/$t.xz' | sha256sum | cut -d' ' -f1)\" = $AUDIO_TOPOLOGY_SHA256 ]"
  # The speakers' correction filter, in a file this root's PipeWire parses.
  check as_root sh -c "chroot '$M' /usr/bin/spa-json-dump /usr/share/wireplumber/wireplumber.conf.d/51-sp11-speakers.conf >/dev/null"
}

# What the installed files do in this root on either path: dnf's answer to the two repository overrides, udev's and
# systemd's reading of a rule and a unit, the tools' own runs.
assert_payload() {
  local what=$1
  log "$what: payload"
  # The SP11 kernel's Copr projects may offer what the override hides from Fedora's repositories: asked of
  # the root's own dnf, with a repository named as `dnf copr enable` names it. The sensors' override (sp11-sensors
  # 1.16) may add iio-sensor-proxy there.
  as_root sh -c "printf '[copr:copr.fedorainfracloud.org:owner:sp11-kernel-beta]\nname=test\nbaseurl=file:///nonexistent\n' > '$M/etc/yum.repos.d/sp11-copr-test.repo'"
  check as_root sh -c "chroot '$M' /usr/bin/dnf --dump-repo-config='copr:copr.fedorainfracloud.org:owner:sp11-kernel-beta' 2>/dev/null | grep -E '^excludepkgs' | grep -qv 'kernel'"
  check as_root sh -c "chroot '$M' /usr/bin/dnf --dump-repo-config=fedora 2>/dev/null | grep -E '^excludepkgs' | grep -q 'kernel-core'"
  as_root rm -f "$M/etc/yum.repos.d/sp11-copr-test.repo"
  # The Wi-Fi address rule, as this root's udev reads it.
  check as_root chroot "$M" /usr/bin/udevadm verify /usr/lib/udev/rules.d/99-sp11-wifi-address.rules
  # The Bluetooth address helper runs under this root's Python.
  check as_root chroot "$M" /usr/bin/sh -c '/usr/libexec/sp11/sp11-bt-set-addr 0 AA:BB:CC 2>&1 | grep -q "^usage: sp11-bt-set-addr INDEX ADDRESS"'
  # systemd reads the DSP firmware's unit and finds its helper executable.
  check as_root chroot "$M" /usr/bin/systemd-analyze verify /usr/lib/systemd/system/sp11-firmware-extract.service
  # The signed boot images' tool, its unit and its kernel-install plugin (docs/secure-boot.md). In a root without
  # a signed boot image the tool does nothing and says so, and leaves neither an entries file nor a directory on
  # the ESP.
  check as_root chroot "$M" /usr/bin/systemd-analyze verify /usr/lib/systemd/system/sp11-secureboot.service
  # The tool that draws the menu shown while Secure Boot is on, run as sp11-secureboot runs it: with the
  # installed console font and the screen of sp11.env (its own tests are step 26's)
  as_root rm -rf "$M/tmp/sp11-theme"
  check as_root sh -c "printf 'Fedora Linux\nWindows\n' | chroot '$M' /usr/bin/python3 -I /usr/libexec/sp11/sp11-secureboot-theme \
    /usr/share/sp11/fonts/$GRUB_FONT_FILE /tmp/sp11-theme ${GRUB_GFXMODE_VALUE%%,*} | grep -qx '2 labels of [0-9]*x[0-9]* px'"
  check as_root test -s "$M/tmp/sp11-theme/theme.txt"
  as_root rm -rf "$M/tmp/sp11-theme"
  check as_root sh -c "chroot '$M' /usr/libexec/sp11/sp11-secureboot sync | grep -qx 'SYNC: nothing to do (no signed boot image is installed)'"
  check as_root sh -c "chroot '$M' /usr/libexec/sp11/sp11-secureboot status | grep -qx 'RESULT: NOT SET UP: no signed boot image is installed'"
  check as_root sh -c "chroot '$M' /usr/lib/kernel/install.d/96-sp11-secureboot.install add 0.0.0-test /nonexistent"
  check as_root test ! -e "$M/boot/grub2/sp11-secureboot.cfg"
  check as_root test ! -e "$M/boot/efi/$SECUREBOOT_ESP_DIR"
}

# The add-on installed: none, sp11-surface-modem (the model with 5G) or sp11-surface-lcd (the LCD model). The device
# tree follows it. Without the modem package the policy module is not loaded; with it the GNSS feed runs with its
# policy module loaded (the package's %post on the update path, by hand on the live path, as step 50 does). With the
# LCD package its two firmware links reach qcom-firmware's files in this root. Which package holds which file, and
# the requirement on the support package, are step 30's checks.
assert_addon() {
  local addon=$1 dtb=$SP11_DTB_OLED
  log "add-on: ${addon:-none}"
  case "$addon" in sp11-surface-modem) dtb=$SP11_DTB_5G ;; sp11-surface-lcd) dtb=$SP11_DTB_LCD ;; esac
  check as_root grep -qx "GRUB_DEVICETREE=\"$dtb\"" "$M/etc/default/grub"
  if [ "$addon" = sp11-surface-lcd ]; then
    check as_root sh -c "[ \"\$(chroot '$M' /usr/bin/rpm -q --qf '%{VERSION}-%{RELEASE}' sp11-surface-lcd)\" = \"\$(chroot '$M' /usr/bin/rpm -q --qf '%{VERSION}-%{RELEASE}' sp11-surface-support)\" ]"
    for f in qcdxkmsuc8380.mbn qcvss8380.mbn; do
      check as_root chroot "$M" /usr/bin/test -s "/usr/lib/firmware/qcom/x1e80100/microsoft/Denali/$f.xz"
    done
  else
    check as_root sh -c "! chroot '$M' /usr/bin/rpm -q sp11-surface-lcd"
    check as_root test ! -L "$M/usr/lib/firmware/qcom/x1e80100/microsoft/Denali/qcdxkmsuc8380.mbn.xz"
  fi
  if [ "$addon" != sp11-surface-modem ]; then
    check as_root sh -c "! chroot '$M' /usr/bin/rpm -q sp11-surface-modem"
    check as_root sh -c "! chroot '$M' /usr/sbin/semodule -l | grep -qx sp11-gnss"
    return 0
  fi
  check as_root sh -c "[ \"\$(chroot '$M' /usr/bin/rpm -q --qf '%{VERSION}-%{RELEASE}' sp11-surface-modem)\" = \"\$(chroot '$M' /usr/bin/rpm -q --qf '%{VERSION}-%{RELEASE}' sp11-surface-support)\" ]"
  # systemd runs a sleep hook only if it is executable, and nothing on the host runs this one.
  check as_root test -x "$M/usr/lib/systemd/system-sleep/sp11-gnss"
  # GeoClue is told the socket the unit listens on.
  check as_root sh -c "[ \"\$(sed -n 's/^ListenStream=//p' '$M/usr/lib/systemd/system/sp11-gnss.socket')\" = \"\$(sed -n 's/^nmea-socket=//p' '$M/etc/geoclue/conf.d/90-sp11-gnss.conf')\" ]"
  check as_root chroot "$M" /usr/bin/systemd-analyze verify /usr/lib/systemd/system/sp11-gnss.socket \
    /usr/lib/systemd/system/sp11-gnss.service
  check as_root sh -c "chroot '$M' /usr/sbin/semodule -l | grep -qx sp11-gnss"
  check as_root grep -q 'sp11_gnss_var_run_t' "$M/etc/selinux/targeted/contexts/files/file_contexts"
  # The feed's file context from the module; the feed starts from the standard library alone (-IS) and refuses a
  # start without its socket.
  check as_root grep -qE '^/usr/libexec/sp11/sp11-gnss[[:space:]]+--[[:space:]]+[a-z_:]+:sp11_gnss_exec_t:s0$' \
    "$M/etc/selinux/targeted/contexts/files/file_contexts"
  check as_root sh -c "chroot '$M' /usr/libexec/sp11/sp11-gnss 2>&1 | grep -qx 'start through sp11-gnss.socket'"
  # ModemManager's unit still loads with the drop-in.
  check as_root chroot "$M" /usr/bin/systemd-analyze verify /usr/lib/systemd/system/ModemManager.service
}

# The Wi-Fi board file is written on the system by sp11-wifi-board, from the firmware package the root has:
# the file is the package's (a created one, so rpm -V has nothing to say), is a verbatim piece of that root's
# board-2.bin and replaced the marker planted before the install (by the package's trigger on the update path).
assert_wifi_board() {
  local what=$1 d="$M/usr/lib/firmware/ath12k/WCN7850/hw2.0"
  log "$what: Wi-Fi board file"
  check as_root test -s "$d/board.bin"
  check as_root sh -c "[ \"\$(stat -c %a:%U:%G '$d/board.bin')\" = 644:root:root ]"
  check as_root sh -c "! grep -qx stale '$d/board.bin'"
  check as_root chroot "$M" /usr/bin/python3 -I -c 'import lzma; d = "/usr/lib/firmware/ath12k/WCN7850/hw2.0/"; assert open(d + "board.bin", "rb").read() in lzma.decompress(open(d + "board-2.bin.xz", "rb").read())'
  check as_root sh -c "[ \"\$(chroot '$M' /usr/bin/rpm -qf --qf '%{NAME}' /usr/lib/firmware/ath12k/WCN7850/hw2.0/board.bin)\" = sp11-surface-support ]"
  check as_root sh -c "[ -z \"\$(chroot '$M' /usr/bin/rpm -V sp11-surface-support | grep board.bin)\" ]"
  check as_root test ! -e "$d/board.bin.new"
}

# dnf5 with the override in place: a stock kernel offered by a configured repository is hidden, the same package as a
# local RPM is not (that is how SP11 kernels are installed); a run with the excludes disabled proves the probe works.
assert_dnf_override() {
  local probe="$WORK_DIR/verify-support-probe" rpm out   # user-owned: $T is created by root
  log "live path: dnf hides stock kernels in repositories, not local RPMs"
  rm -rf "$probe"; mkdir -p "$probe"/{SPECS,repo}
  printf '%s\n' 'Name: kernel-core' 'Version: 99.0' 'Release: 1' 'Summary: sp11 dnf exclusion probe' 'License: MIT' \
    'BuildArch: noarch' '%description' 'probe' '%files' > "$probe/SPECS/probe.spec"
  rpmbuild -bb --define "_topdir $probe" --define "_rpmdir $probe/repo" --define '_rpmfilename %%{NAME}-%%{VERSION}-%%{RELEASE}.%%{ARCH}.rpm' \
    "$probe/SPECS/probe.spec" >"$probe/rpmbuild.log" 2>&1 || die "cannot build the dnf probe RPM"
  createrepo_c -q "$probe/repo" || die "createrepo_c failed for the dnf probe"
  as_root cp -a "$probe/repo" "$M/sp11-probe-repo"
  printf '[sp11-probe]\nname=sp11 probe\nbaseurl=file:///sp11-probe-repo\ngpgcheck=0\nenabled=1\n' \
    | as_root tee "$M/etc/yum.repos.d/sp11-probe.repo" >/dev/null
  local dnf=(chroot "$M" /usr/bin/dnf5 -q --disablerepo='*' --enablerepo=sp11-probe --setopt=cachedir=/tmp/dnf-probe)
  out=$(as_root "${dnf[@]}" repoquery --available kernel-core 2>&1 || true)
  check test -z "$out"
  out=$(as_root "${dnf[@]}" --setopt=disable_excludes='*' repoquery --available kernel-core 2>&1 || true)
  check grep -q 'kernel-core-0:99.0-1.noarch' <<<"$out"
  rpm=/sp11-probe-repo/kernel-core-99.0-1.noarch.rpm
  out=$(as_root "${dnf[@]}" install --assumeno "$rpm" 2>&1 || true)
  check grep -q 'kernel-core' <<<"$out"
  check sh -c "! grep -qiE 'no match|excluded' <<<\"\$1\"" _ "$out"
  rm -rf "$probe"
}

## 1. Update path: an installed system running the previous support RPM, with a deliberately wrong policy in
##    /etc/default/grub. `rpm -U` with scriptlets must put every value back and rebuild the menu from it.
setup
if [ -n "${SUPPORT_PREVIOUS_RPM:-}" ]; then
  [ -f "$SUPPORT_PREVIOUS_RPM" ] || die "no such RPM: $SUPPORT_PREVIOUS_RPM"
  as_root cp "$SUPPORT_PREVIOUS_RPM" "$M/tmp/"
  as_root chroot "$M" /usr/bin/rpm -U --oldpackage --replacepkgs --define '_pkgverify_level none' "/tmp/${SUPPORT_PREVIOUS_RPM##*/}" \
    || die "rpm -U of ${SUPPORT_PREVIOUS_RPM##*/} failed in the chroot"
fi
FROM_NVR=$(as_root chroot "$M" /usr/bin/rpm -q sp11-surface-support)
NVR=$(basename "$SRPM" .rpm)
log "--- update path: rpm -U over $FROM_NVR with scriptlets"
as_root chroot "$M" /usr/libexec/sp11/sp11-grub-defaults || die "the installed helper failed in the chroot"
as_root install -d "$M/var/lib/sp11"; echo stale | as_root tee "$M/var/lib/sp11/first-boot.done" >/dev/null
as_root sed -i -e 's|^GRUB_GFXMODE=.*|GRUB_GFXMODE=640x480|' -e 's|^GRUB_FONT=.*|GRUB_FONT=|' \
               -e 's|^GRUB_TIMEOUT=.*|GRUB_TIMEOUT=99|' "$M/etc/default/grub"
# An earlier build's font in /boot, as on a system that upgrades: the helper has to replace it with the package's.
echo stale | as_root tee "$M/boot/grub2/fonts/$GRUB_FONT_FILE" >/dev/null
# And a marker in the Wi-Fi board file's place: the package's trigger has to write the real one over it.
echo stale | as_root tee "$M/usr/lib/firmware/ath12k/WCN7850/hw2.0/board.bin" >/dev/null
as_root chroot "$M" /usr/sbin/grub2-mkconfig -o /boot/grub2/grub.cfg >/dev/null 2>&1 \
  || die "grub2-mkconfig failed while staging the pre-upgrade state"
as_root grep -qx 'GRUB_GFXMODE=640x480' "$M/etc/default/grub" || die "pre-upgrade state not staged"
if [ "$FROM_NVR" = "$NVR" ]; then
  # The live root carries the RPM under test (step 50 installed it): rpm refuses a plain -U of an installed NVR.
  log "$NVR is already installed: reinstalling with --replacepkgs (same %posttrans and triggers)"
  as_root chroot "$M" /usr/bin/rpm -U --replacepkgs --define '_pkgverify_level none' "${SET[@]}" \
    || die "rpm -U --replacepkgs of ${SET[*]##*/} failed in the chroot"
else
  as_root chroot "$M" /usr/bin/rpm -U --define '_pkgverify_level none' "${SET[@]}" \
    || die "rpm -U of ${SET[*]##*/} failed in the chroot"
fi
[ "$(as_root chroot "$M" /usr/bin/rpm -q sp11-surface-support)" = "$NVR" ] \
  || die "the chroot ended up with a different package than $NVR"
assert_policy update
assert_ucm update
assert_payload update
assert_wifi_board update
assert_addon "$UNIT_ADDON"
# The other sets and the way back, as on an installed system that gains or loses an add-on: the unit's goes, the
# other comes and goes (the two conflict), and the unit's comes back.
addon_change() {  # NAME present|absent
  if [ "$2" = present ]; then
    log "--- update path: rpm -U ${ADDON_RPM[$1]##*/}"
    as_root chroot "$M" /usr/bin/rpm -U --define '_pkgverify_level none' "/tmp/${ADDON_RPM[$1]##*/}" \
      || die "rpm -U of ${ADDON_RPM[$1]##*/} failed in the chroot"
    assert_addon "$1"
  else
    log "--- update path: rpm -e $1"
    as_root chroot "$M" /usr/bin/rpm -e "$1" || die "rpm -e $1 failed in the chroot"
    assert_addon ""
  fi
}
[ -z "$UNIT_ADDON" ] || addon_change "$UNIT_ADDON" absent
for n in sp11-surface-modem sp11-surface-lcd; do
  [ "$n" = "$UNIT_ADDON" ] || { addon_change "$n" present; addon_change "$n" absent; }
done
[ -z "$UNIT_ADDON" ] || addon_change "$UNIT_ADDON" present

## 2. Live path: what 50-build-iso.sh does to the live root — install without scriptlets, then run the
##    helpers explicitly (sp11-grub-modules as well, which step 50 leaves to the installed system). Catches a
##    payload whose helpers do not run in a root that has never booted.
log "--- live path: rpm -U --noscripts plus the explicit helper runs"
setup
as_root chroot "$M" /usr/bin/rpm -U --noscripts --replacefiles --replacepkgs --define '_pkgverify_level none' \
  "${SET[@]}" || die "rpm -U --noscripts of ${SET[*]##*/} failed in the chroot"
as_root chroot "$M" /usr/libexec/sp11/sp11-ucm-apply || die "sp11-ucm-apply failed in the live root"
echo stale | as_root tee "$M/usr/lib/firmware/ath12k/WCN7850/hw2.0/board.bin" >/dev/null
as_root chroot "$M" /usr/libexec/sp11/sp11-wifi-board || die "sp11-wifi-board failed in the live root"
as_root chroot "$M" /usr/libexec/sp11/sp11-grub-defaults || die "sp11-grub-defaults failed in the live root"
as_root chroot "$M" /usr/libexec/sp11/sp11-grub-modules || die "sp11-grub-modules failed in the live root"
if [ -e "$M/usr/share/selinux/packages/sp11-gnss.cil" ]; then
  as_root chroot "$M" /usr/sbin/semodule -i /usr/share/selinux/packages/sp11-gnss.cil \
    || die "semodule -i sp11-gnss.cil failed in the live root"
fi
assert_policy live
assert_ucm live
assert_payload live
assert_wifi_board live
assert_addon "$UNIT_ADDON"
assert_dnf_override
log "live path: GRUB's generator block and the chain module"
# The live path runs no grub2-mkconfig: the Secure Boot generator's block, checked by GRUB's own parser.
check as_root chroot "$M" /usr/bin/sh -c '/etc/grub.d/09_sp11_secureboot > /tmp/sp11-secureboot-block.cfg && /usr/bin/grub2-script-check /tmp/sp11-secureboot-block.cfg'
check as_root test -f "$M/boot/grub2/arm64-efi/chain.mod"

teardown; trap - EXIT
[ "$fail" -eq 0 ] || die "support RPM verification failed (see the FAIL lines above)"
log "support RPM verified on both paths: ${SET[*]##*/}"
