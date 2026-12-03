#!/usr/bin/bash
. "$(dirname "$0")/lib.sh"
require_cmd rpm findmnt bzcat

BASE="$WORK_DIR/iso/rootfs"
as_root test -d "$BASE/usr/lib/modules" || die "no extracted live root at $BASE (run scripts/50-build-iso.sh first)"
declare -a RPMS=()
for n in hexagonrpc libssc iio-sensor-proxy sp11-sensors; do
  r=$(rpm_of "$n"); [ -n "$r" ] || die "no $n RPM in $RPM_DIR (run scripts/45-build-sensors-rpms.sh)"; RPMS+=("$r")
done
DEPS_DIR="$CACHE_DIR/rpm-deps/f$FEDORA_RELEASE"
declare -a DEPS=()
for pkg in $SENSORS_DEPS_PKGS; do
  as_root rpm --root "$BASE" -q --whatprovides "$pkg" >/dev/null 2>&1 && continue
  f=$(ls -t "$DEPS_DIR/$pkg"-[0-9]*.rpm 2>/dev/null | head -1 || true)
  [ -n "$f" ] || die "the live root lacks $pkg and $DEPS_DIR has no RPM for it (run scripts/10-fetch-sources.sh)"
  DEPS+=("$f")
done

T="$WORK_DIR/verify-sensors"; M="$T/merged"
fail=0
check() { if "$@" >/dev/null 2>&1; then log "  ok: $*"; else warn "  FAIL: $*"; fail=1; fi; }
inroot() { as_root chroot "$M" "$@"; }
teardown() {
  for m in dev proc sys; do as_root umount -R "$M/$m" 2>/dev/null || as_root umount -lR "$M/$m" 2>/dev/null || true; done
  as_root umount "$M" 2>/dev/null || as_root umount -l "$M" 2>/dev/null || true
  if [ -z "$(mounts_under "$T")" ]; then as_root rm -rf --one-file-system "$T"; else
    warn "mounts left under $T: $(mounts_under "$T" | tr '\n' ' ')"; fi
}
setup_overlay() {
  teardown
  as_root mkdir -p "$T"/upper "$T"/work "$M"
  as_root mount -t overlay overlay -o "lowerdir=$BASE,upperdir=$T/upper,workdir=$T/work" "$M"
  for m in dev proc sys; do as_root mount --rbind "/$m" "$M/$m"; as_root mount --make-rslave "$M/$m"; done
  as_root install -d "$M/tmp/sensors"
}
stage_rpms() { local f; for f in "$@"; do as_root cp "$f" "$M/tmp/sensors/"; echo "/tmp/sensors/$(basename "$f")"; done; }
trap teardown EXIT
setup_overlay
declare -a IN=(); mapfile -t IN < <(stage_rpms "${DEPS[@]}" "${RPMS[@]}")

log "--- install into an overlay of the live root: ${#DEPS[@]} dependency RPM(s) + ${#RPMS[@]} sensors RPMs"
inroot /usr/bin/rpm -U --test --replacepkgs --define '_pkgverify_level none' "${IN[@]}" \
  || die "the sensors RPMs have unmet dependencies in the live root (see above)"
inroot /usr/bin/rpm -U --replacepkgs --define '_pkgverify_level none' "${IN[@]}" || die "rpm -U of the sensors RPMs failed in the chroot"
for n in hexagonrpc libssc iio-sensor-proxy sp11-sensors; do check inroot /usr/bin/rpm -q "$n"; done
check inroot /usr/bin/rpm -q --whatprovides 'libssc.so.2()(64bit)'

log "--- binaries"
for b in /usr/bin/hexagonrpcd /usr/bin/ssccli /usr/libexec/iio-sensor-proxy /usr/bin/monitor-sensor /usr/bin/qrtr-lookup /usr/bin/sscregistrygen; do
  check as_root test -x "$M$b"
  check as_root sh -c "chroot '$M' /usr/bin/ldd '$b' | grep -v 'not found' >/dev/null && ! chroot '$M' /usr/bin/ldd '$b' | grep -q 'not found'"
done
check as_root sh -c "chroot '$M' /usr/bin/hexagonrpcd 2>&1 | grep -q 'Usage:'"
check as_root sh -c "chroot '$M' /usr/bin/ssccli --help 2>&1 | grep -q -- '--sensor'"
check as_root sh -c "chroot '$M' /usr/bin/ldd /usr/libexec/iio-sensor-proxy | grep -q libssc.so.2"
check as_root sh -c "chroot '$M' /usr/bin/ldd /usr/bin/ssccli | grep -q libqmi-glib.so"

log "--- integration"
check as_root sh -c "chroot '$M' /usr/bin/getent passwd fastrpc >/dev/null"
check as_root sh -c "chroot '$M' /usr/bin/getent group fastrpc >/dev/null"
check as_root test -f "$M/usr/lib/systemd/system/hexagonrpcd-adsp-sensorspd.service"
check as_root grep -q '^Conflicts=suspend.target' "$M/usr/lib/systemd/system/hexagonrpcd-adsp-sensorspd.service"
check as_root test -L "$M/usr/lib/systemd/system/suspend.target.wants/sp11-sensors-resume.service"
if as_root chroot "$M" /usr/bin/udevadm verify --help >/dev/null 2>&1; then
  for r in 60-hexagonrpc-fastrpc.rules 81-sp11-sensors.rules 80-iio-sensor-proxy.rules; do
    check inroot /usr/bin/udevadm verify "/usr/lib/udev/rules.d/$r"
  done
else
  warn "  udevadm verify unavailable in this root; rules not syntax-checked"
fi
for u in sp11-sensors-online.service sp11-sensors-resume.service hexagonrpcd-adsp-sensorspd.service iio-sensor-proxy.service; do
  check inroot /usr/bin/systemd-analyze verify --man=no "/usr/lib/systemd/system/$u"
done
check as_root grep -q 'ssc-accel' "$M/usr/lib/udev/rules.d/81-sp11-sensors.rules"
check as_root grep -q 'ssc-light ssc-compass' "$M/usr/lib/udev/rules.d/80-iio-sensor-proxy.rules"
check as_root grep -q 'RestrictAddressFamilies=.*AF_QIPCRTR' "$M/usr/lib/systemd/system/iio-sensor-proxy.service"
check as_root sh -c "chroot '$M' /usr/sbin/semodule -l | grep -qx sp11-sensors"
check as_root grep -q PrepareForSleep "$M/usr/libexec/iio-sensor-proxy"
check as_root grep -q systemd_logind_inhibit_var_run_t "$M/usr/share/selinux/packages/sp11-sensors.cil"
check as_root sh -c "bzcat '$M/var/lib/selinux/targeted/active/modules/400/sp11-sensors/cil' | grep -q systemd_logind_inhibit_var_run_t"
check as_root sh -c "bzcat '$M/var/lib/selinux/targeted/active/modules/400/sp11-sensors/cil' | grep -q 'geoclue_t iiosensorproxy_t'"
check as_root grep -q 'net.hadess.SensorProxy.claim-sensor' "$M/usr/share/polkit-1/rules.d/80-sp11-sensors-geoclue.rules"
check as_root grep -qx 'Environment=GIO_MODULE_DIR=/usr/share/empty' "$M/usr/lib/systemd/system/iio-sensor-proxy.service.d/10-sp11.conf"
check as_root test -d "$M/usr/share/empty"
check as_root grep -qF "journalctl -b --no-pager -g 'avc: +denied'" "$M/usr/libexec/sp11/sp11-sensors-check"
check as_root sh -c "! grep -q 'journalctl -k -b --no-pager -g .avc' '$M/usr/libexec/sp11/sp11-sensors-check'"
check as_root sh -c "chroot '$M' /usr/bin/dnf --dump-repo-config=fedora 2>/dev/null | grep -E '^excludepkgs' | grep 'kernel-core' | grep -q 'iio-sensor-proxy'"
as_root sh -c "printf '[copr:copr.fedorainfracloud.org:owner:sp11-packages-beta]\nname=test\nbaseurl=file:///nonexistent\n' > '$M/etc/yum.repos.d/sp11-copr-test.repo'"
check as_root sh -c "chroot '$M' /usr/bin/dnf --dump-repo-config='copr:copr.fedorainfracloud.org:owner:sp11-packages-beta' 2>/dev/null | grep -qE '^excludepkgs = *\$'"
as_root rm -f "$M/etc/yum.repos.d/sp11-copr-test.repo"
for s in sp11-sensors-wait sp11-sensors-check; do check inroot /usr/bin/bash -n "/usr/libexec/sp11/$s"; done
check as_root grep -q 'udevadm trigger --action=add' "$M/usr/libexec/sp11/sp11-sensors-wait"
check as_root sh -c "! grep -qE 'systemctl .*(restart|stop)' '$M/usr/libexec/sp11/sp11-sensors-wait'"

log "--- working directory and guard"
W="$M/var/lib/sp11/hexagonrpc"
check as_root test -L "$W/sensors/config"
check inroot /usr/bin/test -f /var/lib/sp11/hexagonrpc/sensors/config/json.lst
check inroot /usr/bin/test -f /var/lib/sp11/hexagonrpc/sensors/sns_reg.conf
check inroot /usr/bin/test -f /var/lib/sp11/hexagonrpc/socinfo/hw_platform
check as_root test -d "$W/sensors/persist/registry"
check as_root test ! -e "$W/sensors/registry"
check as_root test -s "$W/sensors/persist/registry/sns_reg_config"
check test "$(as_root chroot "$M" /usr/bin/stat -c %U /var/lib/sp11/hexagonrpc/sensors/persist)" = fastrpc
check test "$(as_root chroot "$M" /usr/bin/stat -c %U /var/lib/sp11/hexagonrpc/sensors/persist/registry)" = fastrpc
check test "$(as_root chroot "$M" /usr/bin/stat -c %U /var/lib/sp11/hexagonrpc/sensors/persist/registry/sns_reg_config)" = fastrpc
check as_root sh -c "chroot '$M' /usr/bin/runuser -u fastrpc -- /usr/bin/sh -c 'cd /var/lib/sp11/hexagonrpc/sensors/persist && echo x > fstempfile && mv fstempfile registry/sp11-write-test && rm registry/sp11-write-test'"
check as_root test ! -e "$W/sensors/persist/fstempfile"
check as_root test ! -e "$W/sensors/persist/registry/sp11-write-test"
check as_root sh -c "grep -q '^version=' '$W/sensors/persist/sns_reg_version'"
check as_root test -s "$W/sensors/persist/parsed_file_list.csv"
check as_root test ! -e "$W/sensors/persist/registry/sns_reg_version"
check test "$(as_root chroot "$M" /usr/bin/stat -c %U /var/lib/sp11/hexagonrpc/sensors/persist/sns_reg_version)" = fastrpc
# The copy must hold exactly the payload's files (compared by name; a bare count once differed transiently), with
# the payload's modification times (tmpfiles' C keeps them; the framework compares them with its registry).
# ($T is root-owned; the listings go next to it, written as the build user.)
LST="$WORK_DIR/verify-sensors-lists"; rm -rf "$LST"; mkdir -p "$LST"
as_root sh -c "cd '$M$SENSORS_PAYLOAD_DIR/sensors/registry' && find . -type f | sort" > "$LST/payload.lst"
as_root sh -c "cd '$W/sensors/persist/registry' && find . -type f | sort" > "$LST/copy.lst"
check test "$(as_root stat -c %Y "$W/sensors/persist/registry/tdm_uid.bin")" = "$(as_root stat -c %Y "$M$SENSORS_PAYLOAD_DIR/sensors/registry/tdm_uid.bin")"
check cmp -s "$LST/payload.lst" "$LST/copy.lst"
cmp -s "$LST/payload.lst" "$LST/copy.lst" \
  || warn "  registry copy differs from the payload: $(comm -3 "$LST/payload.lst" "$LST/copy.lst" | tr -s '\t\n' '  ')"
log "  registry copy: $(grep -c . "$LST/copy.lst") files, payload $(grep -c . "$LST/payload.lst")"
rm -rf "$LST"
check as_root grep -q '^ExecStart=/usr/bin/stdbuf -oL /usr/bin/hexagonrpcd -R /var/lib/sp11/hexagonrpc -f /dev/fastrpc-adsp -d adsp -s$' \
  "$M/usr/lib/systemd/system/hexagonrpcd-adsp-sensorspd.service.d/10-sp11.conf"
check as_root grep -q '^ExecCondition=+/usr/libexec/sp11/sp11-sensors-guard$' "$M/usr/lib/systemd/system/hexagonrpcd-adsp-sensorspd.service.d/10-sp11.conf"
check as_root sh -c "! grep -qE '^(ExecStartPre|RestartPreventExitStatus)=' '$M/usr/lib/systemd/system/hexagonrpcd-adsp-sensorspd.service.d/10-sp11.conf'"
check inroot /usr/libexec/sp11/sp11-sensors-guard
check as_root test -s "$M/run/sp11-sensors/attaches"
check as_root sh -c "chroot '$M' /usr/bin/touch /run/sp11-sensors/resume && chroot '$M' /usr/libexec/sp11/sp11-sensors-guard"
check as_root test ! -e "$M/run/sp11-sensors/resume"
check test "$(as_root cat "$M/run/sp11-sensors/attaches")" = 1
check test "$(as_root cat "$M/run/sp11-sensors/resume-attaches")" = 1
check as_root sh -c "echo 12 > '$M/run/sp11-sensors/attaches'; chroot '$M' /usr/libexec/sp11/sp11-sensors-guard; [ \$? -eq 3 ]"
check as_root sh -c "chroot '$M' /usr/bin/touch /run/sp11-sensors/resume; chroot '$M' /usr/libexec/sp11/sp11-sensors-guard; [ \$? -eq 3 ]"
check test "$(as_root cat "$M/run/sp11-sensors/attaches")" = 13
check as_root grep -q '^ExecStart=/usr/bin/touch /run/sp11-sensors/resume$' "$M/usr/lib/systemd/system/sp11-sensors-resume.service"
check as_root grep -q '^ExecStart=-/usr/bin/systemctl reset-failed hexagonrpcd-adsp-sensorspd.service$' "$M/usr/lib/systemd/system/sp11-sensors-resume.service"
check inroot /usr/bin/bash -n /usr/libexec/sp11/sp11-sensors-reset
check as_root sh -c "! chroot '$M' /usr/bin/rpm -q --scripts sp11-sensors | grep -q 'dracut -f'"
check as_root sh -c "chroot '$M' /usr/bin/rpm -q --triggers sp11-sensors | grep -q 'dracut -f'"
check as_root sh -c "grep -q 'Could not remove' '$M/usr/bin/hexagonrpcd'"
check as_root sh -c "grep -q 'Could not write file' '$M/usr/bin/hexagonrpcd'"
check as_root sh -c "grep -q 'Could not fetch large input buffers' '$M/usr/bin/hexagonrpcd'"
check as_root sh -c "! grep -q \"Large (>256B) input buffers aren't implemented\" '$M/usr/bin/hexagonrpcd'"
check as_root sh -c "grep -q '/sensors/persist/' '$M/usr/bin/hexagonrpcd'"
check as_root sh -c "grep -q '/sensors/persist/registry' '$M/usr/bin/hexagonrpcd'"
check as_root test ! -e "$M/usr/lib/dracut/modules.d/95sp11-sensors"

log "--- payload under $SENSORS_PAYLOAD_DIR"
P="$M$SENSORS_PAYLOAD_DIR"
n_lst=$(as_root sh -c "tr -d '\r' < '$P/sensors/config/json.lst' | grep . | sort -u | wc -l"); n_json=$(as_root find "$P/sensors/config" -name '*.json' | wc -l)
check test "$n_lst" -gt 0
for j in 8380_crd_lsm6dsv_display.json 8380_crd_tcs3430_0.json; do
  stamp=$(as_root sh -c "grep -o '\"$j\":{[^}]*}' '$P/sensors/registry/sns_reg_config'" | sed -n 's/.*"data":"\([0-9]*\)".*/\1/p')
  check test -n "$stamp"
  check test "$(as_root stat -c %Y "$P/sensors/config/$j")" = "$stamp"
done
check test "$n_json" -ge "$n_lst"
check as_root sh -c "tr -d '\r' < '$P/sensors/config/json.lst' | while read -r j; do [ -z \"\$j\" ] || [ -f '$P/sensors/config/'\"\$j\" ] || exit 1; done"
check as_root grep -q 'file=input=json.lst' "$P/sensors/sns_reg.conf"
check as_root sh -c "! grep -q \$'\\r' '$P/sensors/sns_reg.conf' '$P/sensors/config/json.lst' '$P'/socinfo/*"
check test "$(as_root find "$P/sensors/registry" -type f | wc -l)" -ge 100
check as_root test -s "$P/sensors/registry/sns_reg_config"
check as_root test -s "$P/sensors/registry/sns_secure_database.bin"
check as_root sh -c "grep -q '^version=' '$P/sensors/registry-parent/sns_reg_version'"
check as_root test -s "$P/sensors/registry-parent/parsed_file_list.csv"
check as_root test ! -e "$P/sensors/registry/sns_reg_version"
check as_root test ! -e "$P/sensors/registry/parsed_file_list.csv"
for f in hw_platform soc_id revision platform_version platform_subtype platform_subtype_id; do check as_root test -s "$P/socinfo/$f"; done
check test "$(as_root sh -c "tr -d '\r\n' < '$P/socinfo/hw_platform'")" = CRD
check test -z "$(as_root find "$P" -type f ! -perm 0644 | head -1)"
check test -z "$(as_root find "$P" -type d ! -perm 0755 | head -1)"
check as_root sh -c "chroot '$M' /usr/bin/runuser -u fastrpc -- /usr/bin/cat '$SENSORS_PAYLOAD_DIR/sensors/registry/sns_reg_config' >/dev/null"
log "  payload: $n_json JSON configs ($n_lst listed), $(as_root find "$P/sensors/registry" -type f | wc -l) registry files"

log "--- erase"
inroot /usr/bin/rpm -e sp11-sensors || die "rpm -e sp11-sensors failed"
check as_root test ! -e "$P"
check as_root test ! -e "$M/usr/lib/systemd/system/hexagonrpcd-adsp-sensorspd.service.d"
check as_root test ! -e "$M/usr/share/dnf5/repos.override.d/92-sp11-sensors.repo"
check as_root test ! -e "$M/var/lib/sp11/hexagonrpc"
check as_root sh -c "! chroot '$M' /usr/sbin/semodule -l | grep -qx sp11-sensors"

if [ -n "${SENSORS_PREVIOUS_RPMS:-}" ]; then
  log "--- upgrade from: $SENSORS_PREVIOUS_RPMS"
  declare -a PREV=() KEEP=() NEW=(); prev_names=""
  for f in $SENSORS_PREVIOUS_RPMS; do
    [ -f "$f" ] || die "no such RPM: $f"
    PREV+=("$f"); prev_names="$prev_names $(rpm -qp --qf '%{NAME}' "$f")"
  done
  for f in "${RPMS[@]}"; do
    n=$(rpm -qp --qf '%{NAME}' "$f")
    case " $prev_names " in *" $n "*) NEW+=("$f");; *) KEEP+=("$f");; esac
  done
  [ "${#NEW[@]}" -gt 0 ] || die "SENSORS_PREVIOUS_RPMS names no package of the current set"
  setup_overlay
  declare -a OLD_IN=(); mapfile -t OLD_IN < <(stage_rpms "${DEPS[@]}" "${KEEP[@]}" "${PREV[@]}")
  inroot /usr/bin/rpm -U --oldpackage --replacepkgs --define '_pkgverify_level none' "${OLD_IN[@]}" || die "rpm -U of the previous release failed in the chroot"
  for f in "${PREV[@]}"; do check inroot /usr/bin/rpm -q "$(rpm -qp --qf '%{NAME}-%{VERSION}-%{RELEASE}' "$f")"; done
  as_root test -e "$M/usr/lib/dracut/modules.d/95sp11-sensors" && log "  the previous release carries the initramfs hook; the upgrade must take it out"
  inroot /usr/bin/ln -sf /dev/null /etc/systemd/system/hexagonrpcd-adsp-sensorspd.service
  declare -a NEW_IN=(); mapfile -t NEW_IN < <(stage_rpms "${NEW[@]}")
  inroot /usr/bin/rpm -U --test --define '_pkgverify_level none' "${NEW_IN[@]}" || die "the upgrade has unmet dependencies in the live root (see above)"
  inroot /usr/bin/rpm -U --define '_pkgverify_level none' "${NEW_IN[@]}" || die "rpm -U of the upgrade failed in the chroot"
  for f in "${NEW[@]}"; do check inroot /usr/bin/rpm -q "$(rpm -qp --qf '%{NAME}-%{VERSION}-%{RELEASE}' "$f")"; done
  for f in "${PREV[@]}"; do check as_root sh -c "! chroot '$M' /usr/bin/rpm -q '$(rpm -qp --qf '%{NAME}-%{VERSION}-%{RELEASE}' "$f")'"; done
  check as_root test ! -e "$M/usr/lib/dracut/modules.d/95sp11-sensors"
  check as_root test -L "$M/etc/systemd/system/hexagonrpcd-adsp-sensorspd.service"
  check as_root test -f "$M/usr/lib/systemd/system/hexagonrpcd-adsp-sensorspd.service"
  check as_root grep -q '^ExecCondition=+/usr/libexec/sp11/sp11-sensors-guard$' "$M/usr/lib/systemd/system/hexagonrpcd-adsp-sensorspd.service.d/10-sp11.conf"
  check as_root sh -c "! grep -qE '^(ExecStartPre|RestartPreventExitStatus)=' '$M/usr/lib/systemd/system/hexagonrpcd-adsp-sensorspd.service.d/10-sp11.conf'"
  check as_root test -f "$M/usr/lib/tmpfiles.d/sp11-sensors.conf"
  check inroot /usr/bin/test -f /var/lib/sp11/hexagonrpc/sensors/config/json.lst
  check as_root test -s "$W/sensors/persist/registry/sns_reg_config"
  check as_root test ! -e "$W/sensors/registry"
  check as_root sh -c "grep -q '^version=' '$W/sensors/persist/sns_reg_version'"
  check as_root test ! -e "$W/sensors/persist/registry/sns_reg_version"
  check test "$(as_root chroot "$M" /usr/bin/stat -c %U /var/lib/sp11/hexagonrpc/sensors/persist)" = fastrpc
  check test "$(as_root chroot "$M" /usr/bin/stat -c %U /var/lib/sp11/hexagonrpc/sensors/persist/registry)" = fastrpc
  check as_root sh -c "chroot '$M' /usr/sbin/semodule -l | grep -qx sp11-sensors"
  check as_root sh -c "bzcat '$M/var/lib/selinux/targeted/active/modules/400/sp11-sensors/cil' | grep -q systemd_logind_inhibit_var_run_t"
  check as_root sh -c "bzcat '$M/var/lib/selinux/targeted/active/modules/400/sp11-sensors/cil' | grep -q 'geoclue_t iiosensorproxy_t'"
  check as_root test -f "$M/usr/share/polkit-1/rules.d/80-sp11-sensors-geoclue.rules"
  check as_root grep -q PrepareForSleep "$M/usr/libexec/iio-sensor-proxy"
  check as_root sh -c "grep -q 'Could not remove' '$M/usr/bin/hexagonrpcd'"
  check as_root sh -c "grep -q 'Could not fetch large input buffers' '$M/usr/bin/hexagonrpcd'"
  check as_root sh -c "grep -q '/sensors/persist/registry' '$M/usr/bin/hexagonrpcd'"
  check as_root test -x "$M/usr/libexec/sp11/sp11-sensors-guard"
  check as_root grep -q 'resume-attaches' "$M/usr/libexec/sp11/sp11-sensors-guard"
  check as_root grep -q '^ExecStart=-/usr/bin/systemctl reset-failed hexagonrpcd-adsp-sensorspd.service$' "$M/usr/lib/systemd/system/sp11-sensors-resume.service"
  check as_root test -x "$M/usr/libexec/sp11/sp11-sensors-reset"
  check as_root sh -c "chroot '$M' /usr/bin/rpm -qf /usr/lib/systemd/system/hexagonrpcd-adsp-sensorspd.service.d/10-sp11.conf | grep -q '^sp11-sensors-'"
  check as_root test ! -e "$M/etc/dnf/libdnf5.conf.d/91-sp11-sensors.conf"
  log "  upgraded:$(for f in "${NEW[@]}"; do basename "$f"; done | tr '\n' ' ')"
else
  log "--- upgrade from a previous release: skipped (SENSORS_PREVIOUS_RPMS=\"<previous hexagonrpc rpm> <previous sp11-sensors rpm>\" runs it)"
fi

teardown; trap - EXIT
[ "$fail" -eq 0 ] || die "sensors RPM verification failed (see the FAIL lines above)"
log "sensors RPMs verified in the live root: $(for f in "${RPMS[@]}"; do basename "$f"; done | tr '\n' ' ')"
