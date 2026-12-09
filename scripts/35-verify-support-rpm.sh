#!/usr/bin/bash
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
  if [ -z "$(mounts_under "$T")" ]; then as_root rm -rf --one-file-system "$T"; else
    warn "mounts left under $T: $(mounts_under "$T" | tr '\n' ' ')"; fi
}
trap teardown EXIT

setup() {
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
    check as_root grep -qxF 'if [ "${lockdown}" = "y" -a -f ${config_directory}/sp11-secureboot.cfg ]; then' "$menu"
    check as_root sh -c "[ \"\$(grep -n 'sp11-secureboot.cfg' '$menu' | head -n 1 | cut -d: -f1)\" -lt \"\$(grep -n '^blscfg\$' '$menu' | head -n 1 | cut -d: -f1)\" ]"
    check as_root chroot "$M" /usr/bin/grub2-script-check /boot/grub2/grub.cfg
  fi
}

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
  check as_root sh -c "chroot '$M' /usr/bin/spa-json-dump /usr/share/wireplumber/wireplumber.conf.d/51-sp11-speakers.conf >/dev/null"
}

assert_payload() {
  local what=$1
  log "$what: payload"
  as_root sh -c "printf '[copr:copr.fedorainfracloud.org:owner:sp11-kernel-beta]\nname=test\nbaseurl=file:///nonexistent\n' > '$M/etc/yum.repos.d/sp11-copr-test.repo'"
  check as_root sh -c "chroot '$M' /usr/bin/dnf --dump-repo-config='copr:copr.fedorainfracloud.org:owner:sp11-kernel-beta' 2>/dev/null | grep -E '^excludepkgs' | grep -qv 'kernel'"
  check as_root sh -c "chroot '$M' /usr/bin/dnf --dump-repo-config=fedora 2>/dev/null | grep -E '^excludepkgs' | grep -q 'kernel-core'"
  as_root rm -f "$M/etc/yum.repos.d/sp11-copr-test.repo"
  check as_root chroot "$M" /usr/bin/udevadm verify /usr/lib/udev/rules.d/99-sp11-wifi-address.rules
  check as_root chroot "$M" /usr/bin/sh -c '/usr/libexec/sp11/sp11-bt-set-addr 0 AA:BB:CC 2>&1 | grep -q "^usage: sp11-bt-set-addr INDEX ADDRESS"'
  check as_root chroot "$M" /usr/bin/systemd-analyze verify /usr/lib/systemd/system/sp11-firmware-extract.service
  check as_root chroot "$M" /usr/bin/systemd-analyze verify /usr/lib/systemd/system/sp11-secureboot.service
  check as_root chroot "$M" /usr/bin/systemd-analyze verify /usr/lib/systemd/system/sp11-tpm-reenroll.service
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
  check as_root test -x "$M/usr/lib/systemd/system-sleep/sp11-gnss"
  check as_root sh -c "[ \"\$(sed -n 's/^ListenStream=//p' '$M/usr/lib/systemd/system/sp11-gnss.socket')\" = \"\$(sed -n 's/^nmea-socket=//p' '$M/etc/geoclue/conf.d/90-sp11-gnss.conf')\" ]"
  check as_root chroot "$M" /usr/bin/systemd-analyze verify /usr/lib/systemd/system/sp11-gnss.socket \
    /usr/lib/systemd/system/sp11-gnss.service
  check as_root sh -c "chroot '$M' /usr/sbin/semodule -l | grep -qx sp11-gnss"
  check as_root grep -q 'sp11_gnss_var_run_t' "$M/etc/selinux/targeted/contexts/files/file_contexts"
  check as_root grep -qE '^/usr/libexec/sp11/sp11-gnss[[:space:]]+--[[:space:]]+[a-z_:]+:sp11_gnss_exec_t:s0$' \
    "$M/etc/selinux/targeted/contexts/files/file_contexts"
  check as_root sh -c "chroot '$M' /usr/libexec/sp11/sp11-gnss 2>&1 | grep -qx 'start through sp11-gnss.socket'"
  check as_root chroot "$M" /usr/bin/systemd-analyze verify /usr/lib/systemd/system/ModemManager.service
}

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

assert_dnf_override() {
  local probe="$WORK_DIR/verify-support-probe" rpm out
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
echo stale | as_root tee "$M/boot/grub2/fonts/$GRUB_FONT_FILE" >/dev/null
echo stale | as_root tee "$M/usr/lib/firmware/ath12k/WCN7850/hw2.0/board.bin" >/dev/null
as_root chroot "$M" /usr/sbin/grub2-mkconfig -o /boot/grub2/grub.cfg >/dev/null 2>&1 \
  || die "grub2-mkconfig failed while staging the pre-upgrade state"
as_root grep -qx 'GRUB_GFXMODE=640x480' "$M/etc/default/grub" || die "pre-upgrade state not staged"
if [ "$FROM_NVR" = "$NVR" ]; then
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
addon_change() {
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
check as_root chroot "$M" /usr/bin/sh -c '/etc/grub.d/09_sp11_secureboot > /tmp/sp11-secureboot-block.cfg && /usr/bin/grub2-script-check /tmp/sp11-secureboot-block.cfg'
check as_root test -f "$M/boot/grub2/arm64-efi/chain.mod"

teardown; trap - EXIT
[ "$fail" -eq 0 ] || die "support RPM verification failed (see the FAIL lines above)"
log "support RPM verified on both paths: ${SET[*]##*/}"
