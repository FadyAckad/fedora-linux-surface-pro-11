# Kernel
Fedora's kernel package rebuilt with the SP11 patch set: sources, the build and its checks, revisions,
configuration, the extraction from v23.2, sync state and the CDSP, the rebase to a new Fedora kernel, install and
removal, SELinux.

## Sources and packages

- The inputs: Fedora's `kernel` source RPM for `FEDORA_RELEASE` (`KERNEL_SRPM`, sha256 pinned in `sp11.conf`), the
  SP11 patch set (the kernel fork's commits from `KERNEL_PATCH_BASE_COMMIT` to the gitlink of the submodule
  `linux-sp11`; manifest `docs/kernel-patches.md`) and the fragment `payload/kernel-local`.
- The result: Fedora's package family with the same names, provides and scriptlets (`kernel`, `kernel-core`,
  `kernel-modules{,-core,-extra,-internal}`, `kernel-uki-dtbloader`, `kernel-devel`, ...), uname
  `<version>-<release>.sp11.<rev>.fc<n>.aarch64`.
- The tarball `linux-<version>.tar.xz` is the stable tag's tree (checked for every version built, 7.2.5 to 7.3.8).
  Fedora's own `patch-<x.y>-redhat.patch` (81 files in 7.3.8) is applied before the series and shares only
  `MAINTAINERS` with it.

### The builds, by revision

| Revision | Date | Fedora kernel | Content |
|---|---|---|---|
| 1 | 2026-09-23 | `kernel-7.2.5-300.fc45` | First build |
| 2 | 2026-09-23 | `kernel-7.2.5-300.fc45` | CDSP boot-order patch, dropped |
| 3 and 4 | 2026-09-24 | `kernel-7.2.5-300.fc45` | Configuration only (sync state) |
| 5 | 2026-09-25 | `kernel-7.2.7-300.fc45` | Rebased onto `v7.2.7` |
| 6 | 2026-09-26 | `kernel-7.2.7-300.fc45` | The cameras (`docs/camera.md`) |
| 7 | 2026-09-26 | `kernel-7.2.7-300.fc45` | Front camera privacy LED |
| 8 | 2026-09-27 | `kernel-7.2.7-300.fc45` | IMX681 frame length |
| 9 | 2026-09-28 | `kernel-7.2.7-300.fc45` | OV13858 pixel rate, IMX681 control lock |
| 10 | 2026-10-02 | `kernel-7.2.8-300.fc45` | Rebased onto `v7.2.8` |
| 11 | 2026-10-08 | `kernel-7.2.9-300.fc45` | Rebased onto `v7.2.9` |
| 7.2.11 revision 1 | 2026-10-19 | `kernel-7.2.11-300.fc45` | Rebased onto `v7.2.11` |
| 7.2.11 revision 2 | 2026-10-22 | `kernel-7.2.11-300.fc45` | Three battery-driver fixes |
| 7.2.11 revision 3 | 2026-10-23 | `kernel-7.2.11-300.fc45` | The 5G SKU's device tree with its modem |
| 7.2.11 revision 4 | 2026-10-27 | `kernel-7.2.11-300.fc45` | Deep sleep: root ports, UARTs and crypto engine released |
| 7.2.11 revision 5 | 2026-10-28 | `kernel-7.2.11-300.fc45` | A busy modem no longer aborts a system suspend |
| 7.2.11 revision 6 | 2026-10-28 | `kernel-7.2.11-300.fc45` | Device test of revision 7 plus the clock `sync_state` series |
| 7.2.11 revision 7 | 2026-10-29 | `kernel-7.2.11-300.fc45` | Type-C switch array, GPU fixes, video codec |
| 7.2.11 revision 8 | 2026-10-29 | `kernel-7.2.11-300.fc45` | The 5G modem's data channels for the MBIM driver |
| 7.2.11 revision 9 | 2026-10-31 | `kernel-7.2.11-300.fc45` | The 5G modem kept powered through a sleep; the country re-sent at a radio's start |
| 7.2.11 revision 10 | 2026-10-31 | `kernel-7.2.11-300.fc45` | The country re-send waits for a regulatory answer |
| 7.2.11 revision 11 | 2026-10-31 | `kernel-7.2.11-300.fc45` | The country re-send waits for the answer that carries the country |
| 7.2.11 revision 12 | 2026-11-01 | `kernel-7.2.11-300.fc45` | Diagnostics for the country re-send; a changed country passes the gate, a re-send on world roaming |
| 7.2.11 revision 13 | 2026-11-01 | `kernel-7.2.11-300.fc45` | A known country kept when the 11d scan reports none; the re-send at a radio's start |
| 7.2.14 revision 1 | 2026-11-02 | `kernel-7.2.14-300.fc45` | Rebased onto `v7.2.14` |
| 7.2.14 revision 2 | 2026-11-02 | `kernel-7.2.14-300.fc45` | The wake: no power-on in the touch resume callback, PCIe controllers resumed in parallel |
| 7.2.15 revision 1 | 2026-11-03 | `kernel-7.2.15-300.fc45` | Rebased onto `v7.2.15`; the USB-C retimer told of the connection before its mode |
| 7.2.15 revision 2 | 2026-11-06 | `kernel-7.2.15-300.fc45` | The QRTR-over-glink probe no longer deadlocks when its channel open fails |
| 7.3.3 revision 1 | 2026-11-08 | `kernel-7.3.3-300.fc45` | Rebased onto `v7.3.3` (nine patches now upstream dropped); the crypto engine's node disabled |
| 7.3.3 revision 2 | 2026-11-09 | `kernel-7.3.3-300.fc45` | GPIO wake interrupts kept off the PDC: a suspend with the lid open no longer wakes at once |
| 7.3.3 revision 3 | 2026-11-12 | `kernel-7.3.3-300.fc45` | HDR on DisplayPort and eDP: the connector properties and the packets GNOME's HDR switch needs (`docs/display.md`) |
| 7.3.3 revision 4 | 2026-11-12 | `kernel-7.3.3-300.fc45` | The mixers' DSPPs reserved with every mode set: a compositor's first gamma table costs no mode set (`docs/display.md`) |
| 7.3.3 revision 5 | 2026-11-16 | `kernel-7.3.3-300.fc45` | PCIe 5's controller probed again once a modem that missed the link at boot asserts WAKE# (`docs/modem.md`) |
| 7.3.5 revision 1 | 2026-11-19 | `kernel-7.3.5-300.fc45` | Rebased onto `v7.3.5` (two patches now upstream dropped); the audio patch on 7.3.4's unmap and position fixes |
| 7.3.5 revision 2 | 2026-11-22 | `kernel-7.3.5-300.fc45` | A driver for the TPM behind the TrustZone application `qcom.tz.mssecapp` (`docs/hardware.md`, TPM) |
| 7.3.5 revision 3 | 2026-11-23 | `kernel-7.3.5-300.fc45` | The TPM registered from a work item: the kernel's start does not wait for the TPM's first self test |
| 7.3.5 revision 4 | 2026-11-24 | `kernel-7.3.5-300.fc45` | The LCD model's device tree (PWM backlight, the X1P64100's ten cores, video codec) and `scmi-cpufreq`'s all-boost frequency tables, from the fork's pull request 1; the OLED trees keep their content |
| 7.3.6 revision 1 | 2026-11-28 | `kernel-7.3.6-300.fc45` | Rebased onto `v7.3.6` (four patches now upstream dropped, the POS tablet switch among them) |
| 7.3.6 revision 2 | 2026-11-30 | `kernel-7.3.6-300.fc45` | The 5G tree keeps the OLED tree's model, which Fedora's `qcom-firmware-extract` requires |
| 7.3.8 revision 1 | 2026-12-07 | `kernel-7.3.8-300.fc45` | Rebased onto `v7.3.8`; the amplifiers' gain limited to 0 dB again; the speaker-protection patch's byte controls and calibration diagnostics removed |

Revisions 1 to 11 are one count over 7.2.5 to 7.2.9; from 7.2.11 on a revision is named with its kernel version.
Every revision but 2, 6 and 9 to 12 passed its device round (`docs/verified.md`); the fork branch head of each is
in `docs/kernel-patches.md`. Before 2026-09-23 the project built ooaklee's v23 kernel as `kernel-sp11`
(`7.2.5-jg-0sp11v23.2-qcom-x1e`), with revision 1 (Fedora's LSM stack) and 2 (the POS tablet-mode switch).

## kernel.spec slots and the build

- The buildid slot, the spec's only edit: `# define buildid .local` becomes `%define buildid .sp11.<rev>`; step 20
  dies unless exactly one such line exists.
- The patch slot `Patch999999: linux-kernel-test.patch` receives the series step 10 writes with `git format-patch`
  from the submodule `linux-sp11` (a shallow fetch of the pinned commit back to the base, 291 MB); step 20 checks
  it against the pinned tree (`kernel_series_check` in `lib.sh`) before concatenating it.
- The configuration slot `Source3001: kernel-local` is merged into every configuration; `process_configs.sh` fails
  on a symbol no configuration sets, so `kernel-local` sets the patch set's new symbols
  (`CONFIG_TOUCHSCREEN_MSHW0485`, `CONFIG_VIDEO_IMX681`, `CONFIG_VIDEO_VD55G0`) and every symbol Kconfig derives
  from them.
- Strict patching: the spec applies patches with `git --work-tree=. apply`, no fuzz, exact hunk counts; GNU `patch`
  accepted a hunk one line short that `git apply` refuses.
- The build (step 20): `rpmbuild -bs` on the host with `dist .fc<n>` and `fedora <n>`, then `mock --rebuild` in the
  `MOCK_CONFIG` buildroot with `--uniqueext=sp11-kernel` (a root apart from steps 40 and 45) and `KERNEL_MOCK_OPTS`
  (`--with baseonly`, `--without efiuki kmap doc headers cross_headers kabichk kabidwchk ynl`);
  `kernel-uki-dtbloader`, Workstation's own flavour, is still built. Debuginfo stays on: `--without debuginfo` sets
  `CONFIG_DEBUG_INFO_NONE`, which also drops BTF and what is built on it (sched_ext, BPF qdiscs, io_uring's BPF
  operations, BTF probe arguments), and the configuration would not be Fedora's. The `-debuginfo` packages stay in
  mock's result directory: `mock_rebuild_family` does not copy them.

## Checks on the result

Step 20 checks the built packages: every `KERNEL_PKGS` package at the configured uname; `vmlinuz` and the three
Denali DTBs in `kernel-core` (OLED, 5G and LCD, `docs/lcd.md`), each with its compatible, the 8380 zap shader, the
camera sensors (`sony,imx681`, `ovti,ov13858`, `st,vd55g0`) and the `privacy` LED; PCIe 5 enabled in the 5G tree
and disabled in the others; a driver for every enabled user of the RPMh power
domains and the interconnect (`scripts/sync-state-drivers.py`); the configuration equal to the pinned stock
`kernel-core` (`KERNEL_STOCK_CORE_RPM`; the source RPM's `kernel-aarch64-fedora.config` is only Kconfig's input)
plus the `kernel-local` lines; the patch set's modules and parameters.

- The touch controller is found by its compatible (`microsoft,mshw0485`): the node's path depends on the SoC's
  dtsi (spi10 sits under the QUP wrapper, `/soc@0/geniqup@ac0000`).
- In the configuration comparison only the build's identity and the values Kconfig derives from the buildroot's
  toolchain may differ (`CONFIG_BUILD_SALT`, the `*_VERSION` and `*_VERSION_TEXT` values, the `CC_HAS_*`,
  `CC_CAN_*`, `AS_HAS_*` and kin).
- `sync-state-drivers.py` searches the decompressed zboot image for the compatibles of built-in drivers, as a
  built-in driver may record no module alias. It parses the device tree blob itself, by the Devicetree
  Specification's tokens (`BEGIN_NODE` 1, `END_NODE` 2, `PROP` 3, `NOP` 4, `END` 9, each padded to 4 bytes).

## Revisions

- The pins: `KERNEL_SP11_REV` (in the buildid) and `KERNEL_SP11_REV_SHA256` (`kernel_rev_sha256` in `lib.sh`, over
  the revision number, the effective `kernel-local` lines and the two pinned commits); step 20 refuses a patch set
  or fragment that differs and prints the value to set.
- Bump the revision with every change: `kernel-core` is install-only, and a rebuilt uname with other content would
  own the installed kernel's `/boot` and module paths. A new `KERNEL_FEDORA_VERSION` restarts it at 1 (the
  maintainer's rule since 2026-10-09; the version keeps the uname apart, and `7.2.11-300.sp11.1` sorts after
  `7.2.9-300.sp11.11`); a Fedora rebuild of the same version (`KERNEL_FEDORA_RELEASE`) takes the next number.
- The buildid must not contain `rt|auto|uki|64k|debug`, or `20-grub.install` does not make the kernel the saved
  default.

## Configuration

- Fedora's configuration (`CONFIG_LSM="lockdown,yama,integrity,selinux,bpf,landlock,ipe"`, zboot `vmlinuz`) has
  what the SP11 needs beyond the patch set, except the video clock controller of "Sync state and the CDSP": the
  Surface Aggregator stack (patch 0048 keeps `BATTERY_SURFACE` from binding), pmic_glink's battmgr and UCSI, PAS
  remoteproc,
  pd-mapper, FastRPC, QRTR, ath12k, `BT_QCA`, the X1E audio, GPI DMA, `SPI_QCOM_GENI`, `HIDRAW=y`, `KEYBOARD_GPIO`,
  `PINCTRL_QCOM_SPMI_PMIC` and the camera stack but its two new sensors (`docs/camera.md`).
- `ARM_SCMI_CPUFREQ=m` does not load on its own (modpost cannot generate SCMI-bus aliases); the support RPM loads it
  through `modules-load.d` (Fedora's "Snapdragon WoA Laptop Install" wiki fix).

## Origin of the patch set

- Revision 1's patch set was extracted from the v23.2 kernel (ooaklee's linux_ms_dev_kit-sp11 v23 on jglathe's
  X1E tree, with the 7.2.5 update and the POS patch) by mapping the built DTB's enabled compatibles to modules and
  sources and compile-checking the result before the mock build; a file comparison misses prerequisite commits.
  The patches and what was left out: `docs/kernel-patches.md`.
- SKU-specific code: patch 0035 (the OLED link-rate quirk) matches `DMI_PRODUCT_NAME` exactly against "Microsoft
  Surface Pro, 11th Edition" and never applies on the 5G SKU, whose panel works without it; everything else keys on
  the `microsoft,denali` compatible of both SKUs. ooaklee's ADSP attach series is left out: mainline's PAS driver
  (`lite_pas_id` 0x1f, `lite_dtb_pas_id` 0x29, `qcom_pas_load`) itself restarts the UEFI-started ADSP with the full
  firmware.
- Carried as validated, not cleaned up: `gpi.c` and the AudioReach files are 7.1-based copies missing some 7.2
  changes; ooaklee's re-lift onto 7.2.2 lost touch, pen and the right speaker, so a clean-up needs its own
  revision and device test. The 7.3.3 rebase put `spi-geni-qcom.c` and `lpass-wsa-macro.c` back on upstream's
  code (Rebase to a new Fedora kernel).

## Sync state and the CDSP

No listed feature uses the CDSP, but its fault showed that the boot votes were never released.

- The mechanism: an RPMh power-domain or interconnect provider reaches `sync_state` only once every enabled user
  has its driver bound; until then Linux keeps the boot votes (rails at their highest level, interconnects at full
  bandwidth, sleep included) and, with `DRIVER_DEFERRED_PROBE_TIMEOUT=-1`, neither forces the sync nor prints
  `sync_state() pending`. Fedora lacked two users' drivers: the video clock controller (`SM_VIDEOCC_8550`, on
  `rpmhpd`) and, up to 7.2.15, the crypto engine (`CRYPTO_DEV_QCE`, on `aggre2_noc` and `mc_virt`).
- The symptom: the CDSP enters its first sleep 20 ms after it starts and never wakes: FastRPC's channel open times
  out (`failed to create endpoint`, error -12, no `/dev/fastrpc-cdsp`) and `/sys/kernel/debug/qcom_stats/cdsp`
  stays at `Count: 0`; a restart lasts until the next sleep.
- Reading the state: `/sys/bus/platform/drivers/{qcom-rpmhpd,qnoc-x1e80100}/*/state_synced` (0: still holding);
  `sp11-diag` lists the providers still waiting and, from their non-`active` links in `/sys/class/devlink/`, the
  devices they wait for. Whether a DSP is awake: a QMI ping over QRTR (the kernel-update skill's
  `sp11-dsp-ping.py`; CDSP node 10, ADSP node 5, port 1, the test service 15 of `qrtr-lookup`), the kernel's
  `samples/qmi` ping (message 0x20, the 4-byte `ping` in TLV 0x01); any reply shows the DSP awake, one that cannot
  wake answers nothing. Forcing the sync: write `1` without a newline to `state_synced`; the stuck CDSP answers at
  once.
- The fix: `kernel-local` enables the video clock controller's driver, and patch 0083 disables the crypto engine's
  node in the Denali tree, since 7.3 marks its driver `BROKEN` (`df373d39c6f0`: the engine is shared with the secure
  world and the driver races with it). A disabled node is no user of the interconnect and casts no vote; on 7.2 the
  driver, limited to its hashes because its AES XTS and CTR failed the kernel's self-tests, voted 394 MB/s from its
  probe on (`docs/sleep.md`).
- The CDSP's `sleep_stats` assert around sensor stream changes is a known, separate issue
  (`docs/sensors.md`, Known issues).
- In most boots the CDSP announces its IPCRTR channel early and never acknowledges the open: QRTR's open times out
  after 5 s in the initramfs (`failed to create endpoint`, `rpmsg_dev_probe: failed: -121`), so the initqueue ends
  at about 7 s rather than 2.8 s. Left as is; nothing uses the CDSP's QRTR.
- Up to 7.2.15 revision 1 a QRTR broadcast inside that window deadlocked with the probe, which held its send lock
  into a failed open's unregistration: the name server, holding `qrtr_node_lock` and the node's `ep_lock`, waited
  for the send lock, the probe for `ep_lock`, every QRTR user behind them. Three boots of 2026-11-05/06 sat 212 s in
  dracut-initqueue, udevd unkillable, and ran without battery, Wi-Fi and sensors until a long power press. Patch
  0082 releases the lock before the unregistration: a blocked sender drops its packet and the probe fails as in the
  other boots. The name server's blocking send under `qrtr_node_lock` is left as is.

## Rebase to a new Fedora kernel

Every command with its expected output: `.claude/skills/sp11-kernel-update/`. Rebase straight from the pinned base
onto the new stable tag, whatever lies between (a stable tag contains every earlier one). What each rebase met:

- 7.2.5 to 7.2.11 (revisions 5, 10 and 11, 7.2.11 revision 1): 7.2.6 brought every stable change to the series'
  files (Procedure, step 3); the later rebases met none of its code. Drivers this machine uses changed under it:
  from 7.2.9 `i2c-qcom-geni` selects the serial engine's clock-table entry for 32 or 19.2 MHz and refuses to probe
  without one (X1E's QUP tables carry both; the PS8830 retimers' buses), 7.2.11's WSA macro writes the digital
  volume once its clock runs (`docs/hardware.md`, Audio), and UCSI matches connectors by `reg` (Denali lists 0 and 1
  in order).
- 7.2.11 to 7.2.15 (7.2.14 revision 1, 7.2.15 revision 1): the series unchanged. 7.2.13 changes four drivers this
  machine uses: the WCN7850 power sequencer drives the Wi-Fi enable line low at its probe (`docs/hardware.md`,
  Wi-Fi); the GENI I2C driver keeps a 19.2 MHz source clock unless 32 MHz is already selected (the retimers' buses);
  a PMIC GPIO direction change clears the opposite buffer (the volume keys, the left retimer's reset and supplies,
  the panel's enable); the CCI accumulates its halt-acknowledge resets (the cameras' buses).
- 7.2.15 to 7.3.3 (7.3.3 revision 1): 434 stable commits touch files of the series; nine patches dropped as
  upstream, three adapted, one added (`docs/kernel-patches.md`). Two adaptations undo artefacts of the extraction:
  the QSPI touch patch had deleted 7.2's SPI tracepoints and defined register offsets 7.3's `geni-se.h` names
  (`SE_DMA_TX_IRQ_EN_SET`, not `_EN`); the audio patch had reverted the WSA macro's PM-clock conversion, so the 7.2
  kernels ran that macro on the old clock handling, and its functional change now sits on upstream's PM-clock
  driver. One semantic clash: 7.3's Denali tree asks for a 2.4 MHz DMIC rate (`35ce3c571297`) where the audio patch
  doubled the VA macro's base rate for the same /4 divider, and both together gave /8; the doubling is dropped.
  Fedora's configuration: `CRYPTO_DEV_QCE` gone (Sync state and the CDSP), `QCOM_PAS` and `QCOM_PAS_TEE` split the
  PAS firmware authentication, `HW_RANDOM_QCOM` replaces `CRYPTO_DEV_QCOM_RNG`, modules signed with
  `MODULE_SIG_KEY_TYPE_MLDSA_87`. 7.3 renames the `pci@` nodes to `pcie@` (labels unchanged); step 20's PCIe 5 check
  reads either name.
- 7.3.3 to 7.3.5 (7.3.5 revision 1, straight past 7.3.4): 15 stable commits touch files of the series; two patches
  dropped as upstream, one adapted: 7.3.4 fixes the buffer unmap and the queue mode's position in code the audio
  patch replaces with its own, and the patch takes both fixes in its form. The other changes meet none of the
  series' code (the WSA884x's hwmon range, Compander1's v2.5 addresses, UCSI's alternate-mode check, ath12k's PHY
  count, PERST# lines collected from bridge nodes only, which the Denali trees name in the root ports).
- 7.3.5 to 7.3.6 (7.3.6 revision 1): 28 stable commits touch files of the series; four patches dropped as upstream,
  three adapted (`docs/kernel-patches.md`). 7.3.6 gives the Surface Pro 11 the POS tablet switch (`ee2e7315dedc`)
  and drops its SAM sensors HID node (`f1db1b80190b`), reports the X1E80100 battery's capacity and a full battery
  (`f7c62ebfd912`, `6c8098e04ee4`) and sets the DP debugfs connector pointer. The platform-profile patch sits next
  to 7.3.6's handler list (`b66621ad2a8f`); the `max bpc` patch removes 7.3.6's state check (`54acd0c74eba`) with
  the early state allocation it belongs to.
- Neutral on this unit in 7.3.6: the WSA884x VI sense port declared with two channels (`a6093f98cbfc`), which the
  Denali tree's `qcom,visense-channel-mask = <3>` already set; ath12k signalling a dropped regulatory event
  (`f2576dc0f894`), which 0078's wait checks against the stored country; the PCIe SID map (`5121d76cb9dd`), which
  only `ops_1_9_0` uses.
- On the device (2026-11-29, revision 1), as with revision 4: charging and the battery's state after pmic_glink's
  early rpmsg probe (`0c79a829af36`), both DSPs with their resource tables (`57e43df2e426`, `324103eb65ba`), the
  display under the RCG2, Lucid Ole and DPU changes (`d4e8c6b9aef4`, `72f34d429f6e`, `eb34e2804ce4`,
  `6b93e8b453fa`, `480ba24aa340`). Not read: the battery's USB type (`a49f86cd1333`). The GPU's rail votes
  (`eab0aff8965e`) add an MX vote error that changes nothing on the X1-85 (`docs/display.md`, Known issues).
- Fedora's side of 7.3.5 and 7.3.6: its patch reverts `910b828b22b7` ("phy: qcom: qmp-pcie: Skip PHY reset if
  already up", new in 7.3; upstream's revert `9a07dfa7f6fe` is queued, not in 7.3.6), so a PCIe PHY the firmware
  left running is reset at its first start again (`docs/modem.md`, The link at boot). On the device (2026-11-19):
  FastRPC's assignment of the ADSP's remote heap at its channel's probe (`9e47ad9c562e`) passes (`docs/sensors.md`,
  Kernel); the three PCIe links come up at the first probe under the restored PHY reset and the iATU's DMA bypass
  bit (`efadda401c5c`); the QRTR lines at a wake stay with `743b5c86276b`, which announces the services again.
- 7.3.6 to 7.3.8 (7.3.8 revision 1, straight past 7.3.7): 13 stable commits touch files of the series; no patch
  dropped or adapted (0045's `topology.c` change now sits next to upstream's route fix `562b2cc2aa88`), three
  added (`docs/kernel-patches.md`). 7.3.8 brings upstream's SoundWire fix `6c067677192f` (the interrupt disabled
  before the clock is gated, in the bus stop of `docs/hardware.md`, Speakers silent after a quiet period) and
  PHY revert `9a07dfa7f6fe`, so Fedora's patch drops its own; S24_LE PCM goes out in a 32-bit container
  (`feb416ba626e`).

### Procedure

1. Pin Fedora's kernel in `sp11.conf`: `KERNEL_FEDORA_VERSION`, `KERNEL_FEDORA_RELEASE` and the two checksum lines
   (source RPM, stock `kernel-core`).
2. Rebase a detached copy of `sp11/<old>` onto the new tag in a scratch clone of the submodule (no full clone of
   the fork: the tag comes from kernel.org with `--shallow-exclude=v<old>`), resolve the conflicts and note each
   adaptation as `[sp11: ...]` after the trailers; `git rebase --continue` keeps the author, `git commit` does not.
   `--shallow-exclude` cuts every chain behind a merge of excluded history (a sixth of 7.3's commits), and a cut
   commit shows as a root whose `git show` is the whole tree: the survey of upstream commits runs in a second
   repository fetched with `--shallow-since`, which cuts by date and loses nothing.
3. Review: a clean merge is not a correct one; read every stable change to a file the series touches and compare
   the branches with `git range-diff`. At 7.2.6 `spi_geni_init()` lost its `out_pm` label, and the QSPI path's
   `goto out_pm` merged but did not compile; 7.2.6's SoundWire check `pn >= maxport` merged cleanly but refused the
   CPS feedback port 13 (patch 0050).
4. Compile on the host before the mock build: the directories the series touches and the DTBs, with Fedora's
   configuration plus `kernel-local` (under two minutes).
5. Pin the patch set: `KERNEL_PATCH_BASE_COMMIT` in `sp11.conf`, the rehearsal head as the gitlink of `linux-sp11`
   (fetched from the scratch clone with `--depth=<commits + 1>`, checked out, `git add linux-sp11`; the branch line
   of `.gitmodules`), and `KERNEL_SP11_REV`: 1 for a new Fedora kernel version, the next number otherwise.
6. A local build needs no push: step 10 reads the submodule, and step 20's sync-state check covers Fedora's new
   configuration. Copr's build in the beta project reads the fork, so the series is signed and pushed first
   (`docs/pipeline.md`, Kernel channels); a re-signed copy with the tested tree (`git rev-parse <head>^{tree}`)
   keeps the revision number.
7. Never rewrite a pushed branch (the gitlink pins its head): a fix the device test asks for is a new commit on top
   and a new revision.

## Install and removal

- Install-only: `kernel-core` provides `installonlypkg(kernel)` and `kernel-core-uname-r`, so dnf keeps each SP11
  kernel next to the previous ones (`installonly_limit` 3, counted per package name, the old `kernel-sp11` apart);
  `20-grub.install` makes the added kernel the saved default when `/etc/sysconfig/kernel` has `UPDATEDEFAULT=yes`
  and `DEFAULTKERNEL=kernel-core`. After `kernel-install remove`, `saved_entry` still names the removed entry and
  GRUB boots the first one.
- Space in `/boot`: a 7.3.3 kernel takes 212 MB (step 36, revision 3; about 195 MB up to 7.2, 103 MB of it the
  device trees of every arm64 machine).
  Run `df -h /boot` before an install: in a full `/boot` dracut fails inside `kernel-install`, whose status the
  scriptlets ignore (`|| :`, as Fedora does), so the package installs without an entry and only the transaction's
  output says so.
- A chroot test of the install path needs a real filesystem at `/boot` (an ext4 loop image made from the root, the
  host lacking e2fsprogs); on an overlay root `grub2-editenv` fails (`failed to get canonical path of overlay`),
  so the step 60 simulation cannot check `saved_entry`.

## SELinux

- Fedora's kernel runs the targeted policy enforcing.
- Installations from ISOs built before 2026-09-22 (AppArmor kernels) have SELinux disabled (`selinux=0` in the boot
  arguments, `SELINUX=disabled`); support RPM 3.0 dropped `sp11-selinux-restore`, so such a system needs once:
  `sudo grubby --update-kernel=ALL --remove-args=selinux=0`, `SELINUX=enforcing` in `/etc/selinux/config`,
  `sudo touch /.autorelabel` and a reboot; the relabel and one more reboot follow.
