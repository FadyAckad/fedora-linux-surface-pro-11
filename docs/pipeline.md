# Pipeline
The repository's files, the build tree, the verification steps, the channels on Copr and the step that downloads
their packages, the version and content pins, the WSL host, and shell pitfalls. What each file is for a user:
`docs/guide/layout.md`.

## Repository

What each file is, for a user: `docs/guide/layout.md`. What matters to the pipeline:

- `sp11.conf`: every version, URL, regex, boot-policy string and content pin, sourced through `scripts/lib.sh`; only
  the support RPM's `VERSION=` lives in step 30.
- `rpm/*.spec.in`: the spec templates; `render()` fills their `@KEY@` placeholders, a leftover one fails the build.
- `scripts/NN-*.sh`: the pipeline steps, idempotent; `FORCE=1` rebuilds. `build-all.sh` runs 00, 05, 10, 12, 20,
  25, 30, 32, 40, 45, 47 and 50, then steps 35, 46 and 48, which need step 50's live root (steps 30, 45 and 47 run
  them when it exists). Step 12 takes from Copr the kernel, the support RPM, the signed image and the packages
  channel's four packages its projects hold in the pinned versions, and steps 20, 25, 30, 45 and 47 then only check
  them (Download step). Step 25 builds only on a host with a Secure Boot signing key (`docs/secure-boot.md`).
  Outside the pipeline: `70-export-bt-pairings.sh` (`docs/hardware.md`), `75-export-sensor-registry.sh`
  (`docs/sensors.md`), `sync-state-drivers.py`, step 20's check that the Denali device trees' rail and
  interconnect users all have a driver (`docs/kernel.md`), and `grub-font-cell.py`, step 30's fit of the GRUB
  console font to `gfxterm`'s cell and its check that the font holds the glyphs GRUB's menu draws
  (`docs/fedora-media.md`). `kernel-channel.sh` and `.github/workflows/kernel.yml` build the kernel on Copr (Kernel
  channels); `.github/kernel-verify-standins.sh` gives the workflow's verify job its stand-ins.
  `support-channel.sh` and `.github/workflows/support.yml` build the support RPM in the same two projects (Support
  channel); `packages-channel.sh` and `.github/workflows/packages.yml` build libssc, hexagonrpc, iio-sensor-proxy
  and libdisplay-info in a pair of projects of their own (Packages channel); `copr-lib.sh` holds the Copr
  functions the three channel scripts and step 12 read.
- `payload/`: the support RPM's payload, installed under `/usr/libexec/sp11`, `/etc/grub.d` and `/usr/lib/...`
  (the modem rule and GNSS feed go into `sp11-surface-modem`, the second package of its spec, `docs/modem.md`;
  `91-sp11-lcd.conf` into `sp11-surface-lcd`, the third, `docs/lcd.md`);
  `kernel-local`, a build input of step 20 and part of
  `KERNEL_SP11_REV` (the patch set itself is the kernel fork's, the submodule `linux-sp11` below); `sensors/`
  (`sp11-sensors`' payload, hexagonrpc's sysusers entry and udev rule, the libssc and iio-sensor-proxy patches, the
  unpackaged posture probe); `camera/` (the unpackaged raw-capture probe); `display/` (the libdisplay-info
  patches and the unpackaged display probe); `secureboot/` (the boot stub's patch); `README-iso.txt.in`, the note
  inside the ISO.
- `linux-sp11/` and `hexagonrpc/`: the kernel fork and the hexagonrpc fork as submodules, checked out at the
  pinned commits. The gitlink in the index is the pin: `KERNEL_PATCH_COMMIT`, read by `lib.sh`, with the base
  pinned in `sp11.conf`; `HEXAGONRPC_COMMIT`, read by `sp11.conf` into the release string. Step 10 owns them: a
  fresh checkout gets only the pinned commit (`linux-sp11` back to the base: a shallow fetch by commit id,
  deepened by 64 until the base is an ancestor, 291 MB and 91 s on 2026-11-04; `hexagonrpc` one commit), and a
  checkout must be the pin and clean. `.gitmodules` sets `update = none` and `fetchRecurseSubmodules = false` on
  both: `git submodule update` skips them and no `git fetch` of this repository descends into them, which for
  the kernel fork would pull its whole history (5 GB) for a missing commit.
- `build/`, git-ignored: `cache/` (downloads, source RPMs, checkouts, `rpm-deps/`, the patch series
  `kernel-patches/<commit>/` step 10 writes from the submodule), `kernel/` (step 20's tree and logs; the build runs
  in `/var/lib/mock/<MOCK_CONFIG>-sp11-kernel`), `work/iso/` (the live root, root-owned), `rpms/`, `out/` (the
  ISO and the pairing tarball), `bt-pairings/`, `sensors/` and `hardware.env` (per-unit, private).

## Verification steps

Each check works in an overlay of the live root step 50 extracts (a real ext4 `/boot` loop, grub2 stubs), so it
never touches the host. The stubs (steps 26, 35 and 36) hand every question to the real `grub2-probe`, which
answers for the ext4 `/boot`, where `GRUB_FONT`'s path lies; only the overlay root, which it cannot canonicalise,
gets canned answers. A root step 50 left before a package joined `LIVE_EXTRA_PKGS` lacks it: on a root from
before support 4.11, which requires msitools, steps 35 and 36 stop at the support RPM's `rpm -U` (`msitools is
needed by sp11-surface-support-4.11`) until step 50 runs again or the same install of the cached `rpm-deps` RPMs
(`rpm --root ... -Uvh --noscripts`) adds msitools, libmsi1 and libgcab1 (2026-12-03).

### Step 35: the support RPM

- Installs the support RPM on both paths it reaches a machine: `dnf upgrade` (`rpm -U` with scriptlets) and the
  ISO build (`rpm -U --noscripts` plus the helper runs). After step 50 the live root carries that RPM, so the
  upgrade is a reinstall with `--replacepkgs`; `SUPPORT_PREVIOUS_RPM=<rpm>` installs that build first.
- The set under test is the one the unit of `build/hardware.env` takes: `sp11-surface-support` and its add-on,
  `sp11-surface-modem` for the SKU with 5G, `sp11-surface-lcd` for the LCD model (`support_addon` in `lib.sh`). On
  the update path the unit's add-on then goes, the other comes and goes (the two conflict) and the unit's comes
  back, so every run checks every set and the changes between them (2026-12-02: 132 checks on the 5G unit for
  4.11 from 4.10).
- Both paths plant a marker in the Wi-Fi board file's place before the install and want it replaced by a verbatim
  piece of the root's own `board-2.bin`: by the package's trigger on the update path, by the helper's run on the
  live path, as step 50 does.
- The update path first stages a wrong GRUB policy (`GRUB_GFXMODE=640x480`, an empty `GRUB_FONT`,
  `GRUB_TIMEOUT=99`, a stale font in `/boot`), so a package that installs without applying the `sp11.conf` policy
  to `/etc/default/grub` and the menu fails; both paths compare the font in `/boot` with the package's.
- Its `/boot` image is 200 MB, which the source media's `/boot` (532 MB with the stock kernel and its rescue
  initramfs) overflows: the root must be past step 50's kernel swap.
- From 4.9 the step checks effects only: the GRUB policy and the menu, the selector and the topology
  `sp11-ucm-apply` places, the root's own dnf on the two repository overrides (a repository named as
  `dnf copr enable` names the Copr projects' may offer kernel packages, Fedora's may not), its udev, systemd,
  PipeWire and GRUB reading the package's rule, units, filter and generator block, the tools' own runs, and with
  and without each add-on the device tree in `/etc/default/grub`, the feed's policy module, and the LCD
  package's firmware links reaching `qcom-firmware`'s files in the root.
- One check is of a file's mode: the GNSS sleep hook must be executable, as systemd runs only executable sleep
  hooks and nothing on the host runs this one.
- It no longer greps a shipped file for a line the payload holds, tests for files that versions before 4.3
  removed, or repeats the spec's `%check` and step 30's checks of the two packages. One such check stays: the
  amplifier gain of the two sequences, the speakers' only protection. 111 checks from 4.8 (2026-12-02), where the
  step before made 244.

### Step 36: the kernel install

- Not in `build-all.sh`. Installs the SP11 kernel packages (`KERNEL_PKGS`) as `dnf install` does (`rpm -i` with
  scriptlets, one transaction, next to the previous kernel), then the support RPM with `rpm -U` unless the live root
  carries that version, and checks the BLS entry, `saved_entry`, the initramfs, the menu, `kernel-local` in the
  shipped `config` and the `rpm -e` way back.
- The root first gets an installed system's state: a machine id, Anaconda's `/etc/kernel/cmdline`, to which the
  plugin has to add the SP11 arguments, and an entry for the kernel already installed, written with
  `initrd_generator=none`: its initramfs is not under test, and dracut takes minutes. The `/boot` image is 768 MB,
  for two kernels, two initramfs images and the device tree copies.
- From support 4.0 the initramfs takes the DSP firmware from the package `qcom-firmware-extract` builds, installed
  before the support RPM: by default step 32's build of it, or `FIRMWARE_RPM` (the verify job's stand-in). The
  check wants its `qcadsp8380.mbn.xz` and the support RPM's `adsp_dtb.mbn.xz` link in the initramfs; without the
  package both fail (2026-11-30: 41 checks with it, the two failing without).
- Every firmware name the new kernel's OLED, 5G and LCD trees ask for (their `firmware-name` properties, read with
  `dtc`) must be a file of the support packages: one `sp11-firmware-extract` writes (a `%ghost` entry), a link to
  one, or one of the LCD model's links. A new name fails the step: the helper's list and the spec's `%files` take it
  in a new support version (`docs/hardware.md`, Firmware). With 7.3.6 revision 2 and support 4.11 the step passed
  with 62 checks, the six names among them; a tree with a seventh name or a missing tree failed one check each
  (host, 2026-12-03).
- After an ISO build, pass the support RPM the live root carries as `SUPPORT_PREVIOUS_RPM`: its reinstall's
  `%posttrans` writes the menu an installed system has; `20-grub.install` regenerates it only when
  `/etc/kernel/cmdline` is older than `/etc/default/grub`, and the SP11 plugin rewrites that file first.
- A menu without the policy's `gfxmode` line fails the step, which then prints what only a log shows on GitHub's
  verify job: the times of `/etc/kernel/cmdline`, `/etc/default/grub` and `grub.cfg` (which run wrote the menu),
  the settings, and the output of a fresh `grub2-mkconfig`, which the support RPM's `%posttrans` runs silently.
  `grub2-mkconfig` keeps a file `grub2-script-check` refused as `<output>.new`; the step prints it whole, numbered,
  with control characters shown, as an unclosed quote is reported where the file ends.
- The entry's device tree is the one the unit takes (`load_hardware`): the step installs the unit's support
  packages, each unless the root carries it, and then lets the add-ons go and come as step 35 does, to see the
  entry follow them (2026-12-02: 53 checks, the entry of 7.3.6 revision 2 from the 5G tree to the OLED tree, the
  LCD tree and back).
- A live root built for another unit leaves its own traces: on the root of the 5G unit's ISO the GNSS feed's
  policy module is loaded, which step 35's live path (`--noscripts`) does not remove, so a run for the LCD model
  there fails that one check (2026-12-02).
- `kernel-install` exits non-zero in the chroot (`95-set-boot-entry.install` wants an initramfs the previous
  kernel's entry lacks), so the script judges by the entry, as the RPM's `%posttrans` does with `|| :`; that
  plugin turns `tmp_saved_entry` into `saved_entry`, so a kernel without an initramfs never becomes the default.
  Dracut's `selinux` module is in no initramfs here (`check()` returns 255); systemd loads the policy.

### Steps 25 and 26: the signed boot image

- Step 25 builds the boot stub and the signed image's add-on (`docs/secure-boot.md`). Every run checks the
  package it built or found: the signature against the certificate, the sections present and absent, the kernel
  and device tree sections byte for byte against the `kernel-core` RPM, the requirement on that kernel and, from
  image release 2, the install-only provide. The stub's RPM stays in `build/secureboot`, out of `build/rpms`, which
  the hand-offs and the ISO are filled from: it is a build input, never installed on the device.
- From image release 2 the add-on is `sp11-kernel-secureboot` for every kernel, its version and release the
  kernel's followed by its own (`SECUREBOOT_IMAGE_EVR`), and step 25 writes its source RPM as well, with the three
  files as sources. A mock rebuild of that source RPM, as Copr builds it, carried the same paths, sizes, digests
  and modes (2026-11-28).
- Step 26 is not in `build-all.sh`: the live root must carry another kernel than the one under test. It
  installs the support RPM and, in one transaction, the kernel packages and the add-on, with a FAT filesystem
  on `/boot/efi`, and checks the copies on the ESP, the entries file and the menu (both through
  `grub2-script-check`), the PCR 9 value the install recorded against a computation of its own, with and
  without a boot secret, a changed initramfs carried over by the next `sync`, which leaves that record alone,
  the add-on erased and installed alone, and the kernel's removal. Step 35 runs the menu's theme tool once with
  the installed font.
- Step 26's ESP is a 384 MiB FAT image, mounted with Fedora's options for `/boot/efi`
  (`umask=0077,shortname=winnt`): it holds the signed image and two initramfs files, as a sync writes the new copy
  beside the old one.

### Steps 45 and 46: the sensors stack

- Step 45 builds `hexagonrpc`, `libssc` and `iio-sensor-proxy` with `mock --chain` (`mock_chain` in `lib.sh`) and
  `sp11-sensors` from files (`build_rpm`), always in mock so the host never gets unpackaged libraries. libssc's
  spec applies the patches of `payload/sensors/libssc/` (a change there bumps `LIBSSC_RPM_RELEASE`),
  iio-sensor-proxy's those of `payload/sensors/iio-sensor-proxy/` (a change there bumps
  `IIO_SENSOR_PROXY_RPM_SUFFIX`); the step refuses a proxy without libssc or without the sleep pause.
- The packages channel runs step 45 without the unit's data (`build/hardware.env`, the registry export, Windows'
  driver store): `SENSORS_SRPM_ONLY=1` stops after the chain's three source RPMs, `SENSORS_CHAIN_ONLY=1` checks the
  chain, or builds it, and stops before `sp11-sensors`. Mock is needed only for a build.
- Step 46 installs the four RPMs with scriptlets and the runtime dependencies of `SENSORS_DEPS_PKGS`, matched by
  capability (F45 ships `protobuf-c` as `protobuf3-c`), and checks the installed stack, a write as `fastrpc` and
  the erase; `SENSORS_PREVIOUS_RPMS="<earlier RPMs>"` adds the in-place upgrade.
- Step 46 tells the fork's daemon by messages only the fork's code prints: the registry writes of its `apps_std`,
  release 3's listener (large input buffers) and builder (the persist parent), release 8's registry probe.
- From `sp11-sensors` 1.16 step 46 asks the root's dnf for the repository overrides: Fedora's repositories exclude
  the kernel packages and `iio-sensor-proxy`, a repository named as `dnf copr enable` names the packages
  channel's projects excludes nothing, and an upgrade leaves no `[main]` exclusion behind. With 1.15 the first two
  fail (2026-12-02: 156 checks with the upgrade from 1.15).

### Steps 47 and 48: libdisplay-info

- Step 47 rebuilds Fedora's libdisplay-info source RPM in mock with the upstream commits of
  `payload/display/libdisplay-info/` (`docs/display.md`); the spec applies them with git, because the second
  carries its test's EDID as a git binary patch. Upstream's tests run in the build (66 on 2026-11-12), and the
  step refuses a build in which the two tests of that panel did not pass.
- `LIBDISPLAY_INFO_SRPM_ONLY=1` stops step 47 after the source RPM, for the packages channel; mock is needed only
  for a build.
- The step then compares the rebuild with Fedora's own binary RPM of the same build (`LIBDISPLAY_INFO_STOCK_RPM`):
  the same files and requirements, every library capability and every exported symbol of Fedora's, plus the
  three functions of the DisplayID 2.0 data blocks.
- Step 48, in an overlay of the live root: Fedora's build first, whatever the root carries; the rebuild on top
  with scriptlets; Fedora's build back over it. Each time every file linked against the library resolves its
  symbols (`ldd -r`) and the compositor starts with `LD_BIND_NOW=1`.
- Step 48 also calls the two lookups mutter decides HDR by, through the root's Python, on the EDID of upstream's
  test panel: `type1=0 pq=0 bt2020_rgb=0` with Fedora's build, all three 1 with the rebuild. A rebuild that reads
  no more than Fedora's fails the step.

### Step 60: the remastered root

Optional, not in `build-all.sh`. Checks the remastered root step 50 leaves, the DSP firmware package with every
file the Denali tree requests, and
simulates the installed system's kernel-install hand-off in a chroot: the BLS entry must get the unit's Denali DTB
and the SP11 arguments; on a 5G unit the GNSS feed's policy module, which step 50 loads, must be in the policy
store.

### Cameras

The ISO keeps Fedora's libcamera; step 20 checks the kernel side: sensors, privacy LED, modules
(`docs/camera.md`).

## Kernel channels

- Copr builds the SP11 kernel in two projects of the account `COPR_OWNER` (`COPR_BETA` `sp11-kernel-beta`,
  `COPR_STABLE` `sp11-kernel`, chroot `fedora-45-aarch64`): the beta project for the device round, the stable
  project with copies of the builds that passed it. Copr keeps the five newest builds of a package in a project on
  Pulp storage, as all four are; Fedora Copr has no private projects (unlisted hides a project from the home page
  only).
- `sp11.conf` names the account (`COPR_OWNER`; `CLAUDE.md`, Rules), other files write `<owner>`. Reading needs no
  token: the API and a build's results are public.
- The signed boot image has a pair of projects of its own in the same account (`COPR_IMAGE_BETA`
  `sp11-kernel-5g-secureboot-beta`, `COPR_IMAGE_STABLE` `sp11-kernel-5g-secureboot`; unlisted, the same chroot,
  the package `sp11-kernel-secureboot` alone): an image fits one signing key and one device tree, the kernel's
  packages every unit of the model. Up to 7.3.6 revision 2 the image was built in the kernel's projects.
- The images of 7.3.6 revisions 1 and 2 came into both new projects as Copr builds of their source RPMs, which the
  kernel's beta project kept in its results (2026-12-02; builds 11421481 and 11421483 in the beta project, 11421482
  and 11421485 in the stable one). Each package carries the files and dependencies of the beta project's; the two
  projects sign with keys of their own (`2ca61a898baec76f`, `f0ee0f8d848ec2dd`).
- On the device (2026-12-02) the image's beta project, enabled under the two installed images, offered the same
  two versions. `dnf upgrade sp11-kernel-secureboot` offered to reinstall revision 1's image: the copy carries the
  installed build's files under another build time, and an upgrade that names the package swaps such a build. In an
  overlay of the live root (host, dnf5 5.4.6 and 5.4.8) it did so only with that image's `kernel-core` installed,
  and a plain `dnf upgrade` offered nothing for the image.
- `.github/workflows/kernel.yml` runs `scripts/kernel-channel.sh` in a Fedora 45 container on GitHub's arm64 runner,
  one run at a time (a second push waits instead of submitting the same build again), on a push that touches the
  kernel's inputs (the gitlink, `sp11.conf`, `kernel-local`, the stub's patch, the two spec templates, the
  workflow): on a branch `sp11-kernel-*` the build job and, once the maintainer approves the run in the environment
  `kernel-signing` and the image's beta project lacks the image, the signing job, then the verify job; on `main` the
  promotion. The only action it uses is GitHub's checkout, pinned by commit.
- A push that changes none of those files starts no run (a force push with an unchanged tree included), nor does a
  pull request: such a commit runs only when started by hand (`workflow_dispatch`).
- `build`: step 10 with `KERNEL_ONLY=1` (the kernel's inputs and systemd's source RPM), the chroot's build switches
  from `KERNEL_MOCK_OPTS` (`copr-cli edit-chroot --rpmbuild-with/--rpmbuild-without`), step 20 with
  `KERNEL_SRPM_ONLY=1`, the stub's source RPM from `secureboot_stub_srpm` when the beta project lacks the stub's
  release; both submitted with `COPR_TIMEOUT`, then the five `KERNEL_PKGS` into `build/rpms` and step 20's checks on
  them. A kernel the stable project has is not built again.
- `sign`: the beta project's `kernel-core` and stub into `build/rpms` and `build/secureboot`, step 25 with the key
  in `SECUREBOOT_KEY_DIR`, then `upload`: Copr builds the image's source RPM in the image's beta project, and its
  package must carry step 25's files (`rpm -qp --dump`: paths, sizes, digests, modes). On GitHub the key is
  unlocked with `openssl pkey` into `/dev/shm` for that step and shredded at its end.
- `promote` is one `copr-cli fork` per pair, beta into stable, which copies the newest finished build of each
  package. It looks at both pairs before either fork: the kernel's and the image's beta projects' newest builds
  must be those the checkout pins. A pair whose stable project has the pinned build is not forked again; the
  copies' files are then compared with the beta projects'.
- A fork's build records come at once and its files minutes later (about five on 2026-11-29, when the first run
  compared too early and failed): `promote` waits until every file it compares downloads. Its downloads from Pulp
  vary: the same comparison took 44 s at one merge of 2026-12-02 and 16 min at the next. `fetch` takes the beta
  projects' kernel, stub and image for steps 25, 26 and 36 on the host; `status` prints the pinned kernel's and
  image's states in their beta projects.
- Reads go to Copr's public API, writes through `copr-cli` (2.9 in Fedora 45); a run takes over what Copr already
  has, waits for a build on its way and submits a failed one again. Copr's results keep a build's RPMs at its result
  URL on Pulp storage too (the backend clears only the repository metadata), which the script reads them from.
- Every download from Copr goes through `fetch_files` (`scripts/copr-lib.sh`), which stops the run unless each RPM
  passes `rpmkeys -K` (`digests signatures OK`) against the keys of the six projects. The first RPM of a run fetches
  them from Copr (`pubkey.gpg`) into `build/work/copr-keys`, and the run stops unless their fingerprints are
  `COPR_KEYS` in `sp11.conf`, in the order of the project lines. Copr signs every build of a project, whoever
  submitted it: the check catches a file changed after Copr signed it, not a build submitted with the token.
- A changed key stops every run until `COPR_KEYS` names it: `rpmkeys --dbpath <dir> --import` of the project's
  `pubkey.gpg`, then `rpmkeys --dbpath <dir> --list`, prints its fingerprint.
- Fedora Copr builds hold no user secrets and take no prebuilt RPMs (the server's `DIRECT_RPM_UPLOAD` is off): the
  image goes in as a source RPM. Its normal builders have 140 GB of disk, high-performance ones are given on
  request, a build may run 50 hours. The kernel of 7.3.6 revision 1 built there in 25 minutes (2026-11-29; 32
  Neoverse-V1 cores, `make -j32`), the whole build job took 29 minutes; mock on the 12-core build host took 51
  minutes for 7.3.5 revision 4.
- `verify` (after `sign`, also when it had nothing to sign): steps 36 and 26 on the beta projects' packages in a
  privileged container, in Fedora's live root from the pinned ISO (step 50 with `LIVE_ROOT_ONLY=1`: the live
  image's `kernel-uki-dtbloader` replaced by Fedora's own `kernel-core` of the pinned version, which provides the
  `vmlinuz` the steps want a previous kernel to have), and step 36 with the firmware package and the support RPM
  installed first (`FIRMWARE_RPM`, `SUPPORT_PREVIOUS_RPM`), as on a device; otherwise the kernel's initramfs lacks
  the DSP firmware.
- The verify job gets no Copr token: its downloads are public, and it runs the packages' scriptlets as root.
- The verify job's support RPM is step 30's, built from stand-ins (`.github/kernel-verify-standins.sh`): the 5G
  model's values and `0.0.0` for the firmware version. With them
  comes a stand-in of the package `qcom-firmware-extract` builds: its six files as xz-compressed placeholder ELF
  images, which step 36 installs first (`FIRMWARE_RPM`).
- The job in a privileged fedora:45 container on the host, the workspace another owner's as on GitHub
  (2026-11-29): steps 36 and 26 passed with their 40 and 72 checks for 7.3.6 revision 1, in 7 minutes with the
  ISO cached. On GitHub it passes from support 3.25 on, in 7 minutes with the ISO's download (2026-11-29); the
  first runs failed step 36's menu check, where the Windows entry's generator, scanning the runner's own ESP, had
  written a `mount` warning into `grub.cfg` (`docs/fedora-media.md`, GRUB image, font and modules).
- The device takes the channel's packages through support 3.24's dnf override (`docs/fedora-media.md`, The dnf5
  repository override).
- dnf5 5.4.7 keeps a repository's metadata for 48 hours (`metadata_expire`, 172800 s) unless the repository sets
  its own: Fedora's `updates` sets 6 hours, the channel's repository file nothing. A round within two days of the
  last one lists and installs with `--refresh`; on 2026-11-30, the day after revision 1's round, dnf listed no
  revision 2 without it.
- In GitHub's container jobs root runs git in a workspace that belongs to the runner's user, and git refuses such a
  repository: the build job marks the workspace safe (`safe.directory`), as `actions/checkout` does so only for its
  own commands; without it `lib.sh` found no `linux-sp11` pin (the first run, 2026-11-29). Job logs need a GitHub
  login; the public API shows each job's and step's state.
- The first round through the channel (7.3.6 revision 1, 2026-11-29): Copr built kernel and stub, GitHub signed
  the image after the maintainer's approval, and the device installed both with dnf (`docs/verified.md`).
- `promote` forks the kernel's pair only while the beta project's newest support build, if it has one, is the
  version the checkout holds (Support channel): the fork copies that build too.
- With the image's projects (2026-12-02, host): `status` and `fetch` read them, and `promote` found kernel 7.3.6
  revision 2 and its image in both stable projects and compared them with the beta projects' (builds 11409473 and
  11421485) in 84 s without a call to `copr-cli`. No kernel revision has gone through the image's projects yet:
  the image pair's fork has run only against a stand-in for `copr-cli`, and `upload`'s build call (`submit_to`)
  only for the two images above.

## Support channel

- The support RPM's three packages are built in the kernel's two projects, so a device with one of them enabled
  takes a support version with `dnf upgrade`. `scripts/support-channel.sh` is built like the kernel's script and
  reads the same Copr functions (`scripts/copr-lib.sh`); the version is step 30's `VERSION`, under release 1.
- `build`: step 30 with `SUPPORT_SRPM_ONLY=1` packs the sources and stops after the source RPM, which Copr builds
  in the beta project. Copr's three packages must then equal a build of the same checkout made on the spot by step
  30: the files (paths, sizes, digests, modes), scriptlets, triggers and dependencies. A version the stable project
  has is not built again.
- `promote`: Copr builds the same source RPM in the stable project, once the beta project has a finished build of
  the version, and the stable project's packages must equal the beta project's, which the device round tested. It
  is no fork: `copr fork` copies every package's newest build each time, also one the stable project already has
  (the stub 262.1-1 lies there twice, builds 11406832 and 11409472, one from each kernel promotion), and Copr keeps
  five builds of a package, so support promotions by fork would push the earlier kernels out of the stable
  project. `fetch` takes the beta project's packages into `build/rpms`; `status` prints the build's state.
- `.github/workflows/support.yml` runs `build` on a push to a branch `sp11-support-*` and `promote` on a push to
  `main`, when the push touches the package's inputs: the files directly under `payload/`, the spec template, step
  30, `grub-font-cell.py`, the channel's two scripts or the workflow. `sp11.conf` is no trigger: a value that
  reaches the package needs a new `VERSION` in step 30 anyway. It uses the kernel workflow's Copr token and its
  queue (`concurrency: kernel-channel`), as both write to the same projects; nothing is signed, so no approval.
- A support version: the feature commit on a branch `sp11-support-<version>`, pushed before the device round, as
  a kernel branch is; the round with dnf from the beta project; the record commit on the same branch, the merge,
  the promotion. A version left unmerged in the beta project blocks the kernel's promotion until a newer one is
  merged or its build is deleted there.
- A second build within a round takes a new version, as `dnf upgrade` ignores a rebuild under the same one. A
  version the stable project never had can stay: once its build is deleted from the beta project, the push of the
  replaced commit builds it again, and a device with the first build takes the next with
  `dnf --refresh reinstall` (4.14, twice on 2026-12-09). With the first build still there, `build` compares the
  changed checkout with it and fails.
- On the host (2026-12-01, before the first run): the moved functions give `kernel-channel.sh status` and its
  `promote` comparison as before; in a Fedora 45 container with the build job's tools step 30 made the source RPM
  and, with `rpmbuild`, packages the comparison finds equal to the host's mock build and different from 4.6's.
- The first run (support 4.7, 2026-12-01): the push of the branch started the build job, which took 3 min 38 s;
  Copr's build 11418604 waited 33 s and ran 2 min 19 s. Its two packages equal the host's 4.7, which the device
  had from files, in files, scriptlets, triggers, dependencies and the inputs hash, and carry the beta project's
  key. The device then reinstalled both from the repository (`docs/verified.md`).
- The first promotion (2026-12-01, at that branch's merge): the `promote` job took 2 min 37 s; Copr's build
  11418631 in the stable project waited 27 s and ran 1 min 13 s, and its packages equal the beta project's. The
  two projects sign with different keys (beta `4c19420f80b55639`, stable `97ac88951578a44f`): a system that
  enables the stable repository imports its key once.
- Support 4.8 (2026-12-02) was the first version the device took as an upgrade from the beta project (build
  11419995), with `dnf --refresh upgrade` of the two packages.

## Packages channel

- The sensors stack's three built packages (`libssc` with `libssc-devel`, `hexagonrpc`, `iio-sensor-proxy`) and
  `libdisplay-info` are built in a pair of projects of their own in the account `COPR_OWNER`
  (`COPR_PACKAGES_BETA` `sp11-packages-beta`, `COPR_PACKAGES_STABLE` `sp11-packages`, chroot `fedora-45-aarch64`),
  not in the kernel's: two of them replace Fedora packages, and `libdisplay-info` is not on the ISO
  (`docs/display.md`). `sp11-sensors` (this unit's registry and Windows' configuration) and `sp11-iptsd` stay host
  builds (owner, 2026-12-02).
- `scripts/packages-channel.sh` is built like the kernel's script; `copr-lib.sh` names the packages, the
  version-release each has at Copr from `sp11.conf` and their files (`PACKAGES`, `PACKAGE_VR`, `PACKAGE_FILES`).
- `build`: step 10 with `PACKAGES_ONLY=1`, steps 45 and 47 with `SENSORS_SRPM_ONLY=1` and
  `LIBDISPLAY_INFO_SRPM_ONLY=1`, and the four source RPMs submitted in the order libssc, hexagonrpc,
  iio-sensor-proxy, libdisplay-info. iio-sensor-proxy builds against `libssc-devel`, which only the project's own
  repository has: it goes in with `--after-build-id` of libssc's build, unless that one has finished. Then the
  packages into `build/rpms`, steps 45 (`SENSORS_CHAIN_ONLY=1`) and 47 check them as their own, and
  libdisplay-info's `builder-live.log.gz` must show upstream's two tests of the panel passed and no failure. A set
  the stable project has is not built again.
- `promote` is one `copr-cli fork`, beta into stable, once every package's newest finished build in the beta
  project is the pinned one: a fork copies each package's newest build. A stable project that has the pinned
  versions is not forked again; the copies' files are compared with the beta project's. `fetch` takes the beta
  project's packages into `build/rpms`; `status` prints each one's state.
- `.github/workflows/packages.yml` runs `build` on a push to a branch `sp11-packages-*` and `promote` on a push to
  `main`, when the push touches the packages' inputs: the `hexagonrpc` gitlink, `sp11.conf`, the four spec
  templates, hexagonrpc's sysusers entry and udev rule, the libssc, iio-sensor-proxy and libdisplay-info patches,
  steps 45 and 47, the channel's two scripts or the workflow. It has its own queue (`concurrency:
  packages-channel`), so a second push waits instead of submitting the same builds again, and uses the Copr token
  of the other two workflows.
- A device takes the packages with `dnf copr enable` of either project. `sp11-sensors` 1.16 keeps Fedora's
  `iio-sensor-proxy` out of every repository but these two (`docs/fedora-media.md`, The dnf5 repository
  override). `libdisplay-info` needs no override: Fedora's build of the same version sorts below the rebuild
  (`2.fc45` against `2.sp11.1.fc45`), a later Fedora build replaces it (`docs/display.md`, Known issues).
- A change to one of the four: the change on a branch `sp11-packages-<topic>`, pushed before the device round; the
  round with dnf from the beta project; the record commit on the same branch, the merge, the promotion.
- Before the first run (2026-12-02, host): mock builds of the five RPMs from the pins carried the files of the
  tested ones (`rpm -qp --dump`: paths, sizes, digests, modes). Against a stand-in of Copr's API and `copr-cli`
  both jobs passed in a fedora:45 container with the workflow's tool lists, from a clone without the submodule,
  and refused a stable copy with another file, a beta project whose newest hexagonrpc was not the pinned one and a
  libdisplay-info log without the panel's test. Copr answers 404 for a project that does not exist.
- The first run (2026-12-02): the push of the branch started the build job, which took 5 min; Copr built the four
  in the beta project (builds 11421875 to 11421878, key `4b98b42e6d6ab996`). iio-sensor-proxy, queued with
  `--after-build-id`, started after libssc's build and took `libssc-devel` from the project's own repository
  (`copr_base` in its log). libdisplay-info's log showed the panel's two tests among 66 passed, none failed. The
  five files carry the tested ones' files, dependencies, scriptlets and recorded inputs.
- On the device (2026-12-02, `docs/verified.md`): `sp11-sensors` 1.16, the beta project enabled, `libssc` and
  `libdisplay-info` reinstalled from it; `rpm -Vp --nomtime` of the four packages it offers against the installed
  ones printed nothing.
- The first promotion (the merge of 2026-12-02, 14:39 UTC): the fork made the four build records at once; Copr
  signed the copies with the stable project's key `90cda15959172e0a` from 14:42 to 14:53 UTC and served their files
  from about 15:14 UTC, and `promote` passed after 35 min with copies equal to the beta project's in files,
  dependencies and scriptlets. The stable project's repository listed no package at 15:19 UTC and the packages
  at 16:34 UTC.

## Download step

- Step 12 (`scripts/12-fetch-copr-rpms.sh`, in `build-all.sh` after step 10) takes into `build/rpms` what the beta
  projects hold as a finished build of the pinned versions: the kernel's five `KERNEL_PKGS` and the support RPM's
  three packages from the kernel's, libssc with libssc-devel, hexagonrpc, iio-sensor-proxy and libdisplay-info from
  the packages channel's. Steps 20, 30, 45 and 47 then find packages of their version and check them as they check
  their own; step 45 builds the chain again when one of its three is missing.
- It only reads, through Copr's public API and result URLs: no Copr account, no token, no `copr-cli`. A package
  `build/rpms` holds under the pinned version's file name stays; one Copr lacks is left to its step, which builds
  it; with `FORCE=1`, which makes the steps rebuild, it takes nothing. A project that does not exist stops it.
- On a host with the Secure Boot key (`SECUREBOOT_KEY_DIR`) it also takes the beta project's stub into
  `build/secureboot` and the image from the image's beta project, the image only when its recorded `Inputs:`
  equal what step 25 would build from on this host (`secureboot_image_inputs` in `lib.sh`, which step 25 uses
  too): the stub's inputs, the `kernel-core` RPM file's checksum, the unit's device tree, the certificate's
  checksum. An image of another key or model is left out and step 25 signs one.
- Everything comes from the beta projects. The stable project's copy of `kernel-core` has the same files under
  another signature, so another file checksum: an image, built beside the beta project's file, would not be
  accepted beside it. A version is built in the beta project first; Copr keeps a package's five newest builds.
- The channels' `build` jobs do not run it: they compare Copr's package with one built on the spot from the
  checkout (Kernel channels, Support channel).
- With Copr's support RPM of the pinned version in `build/rpms`, a payload change under the same `VERSION` stops
  step 30 (Versions and content pins), where before it stopped only after a build of that version on the host.
- 2026-12-02, host, a clone with an empty `build/rpms`: kernel 7.3.6 revision 2 (build 11409161) and support 4.9
  (build 11420213) in 18 s, the same with no token in the home directory; step 20 checked the kernel in 10 s and
  step 30 accepted the support RPM. With the key directory: the stub and the image (build 11421483) in 3 s, and
  step 25 accepted the image without signing.
- The same day the image was left out, with step 25 named as the one to sign, for another certificate and for a
  `hardware.env` of the model without 5G; a revision Copr lacks (`KERNEL_SP11_REV=9`) was left to step 20.
- For the ISO of 2026-12-02 (afternoon) step 12 took the packages channel's four beta builds (11421875 to 11421878)
  in 8 s; steps 45 and 47 accepted them, and step 50 put the sensors stack's three on the ISO.

## Versions and content pins

`CLAUDE.md` lists the version variables; here are rationale and enforcement.

- Support RPM: bump `VERSION=` in `scripts/30-build-support-rpm.sh` whenever the payload changes, so `dnf upgrade`
  works; its `%posttrans` must run `sp11-grub-defaults` before regenerating `grub.cfg`, or a changed policy never
  reaches the machine (as up to 2.3); step 35 guards it.
- Input hashes: steps 30, 45 and 47 record `inputs_sha256` (`lib.sh`; the payload, the spec template, the rendered
  `sp11.conf` values, for step 30 also `grub-font-cell.py`, for step 45 also the
  registry export and the DriverStore package, for step 47 the patches and the source RPM's checksum) as
  `Inputs:` in the RPM description and die when the cached RPM of the same version was built from other
  inputs, `FORCE=1` or not. The hash covers repo-relative
  paths, so a payload rename invalidates it too.
- The input hash does not cover the host's tools. Up to support 4.3 step 30 compiled `sp11-bt-set-addr` with the
  host's gcc and linked glibc's startup code in, which differs between a Fedora 44 and a Fedora 45 host (support
  3.9 and 3.10: 72512 and 72608 bytes, the helper's own object code the same). Since 4.4 the package holds no
  compiled file; its font and compressed topology come from `grub2-mkfont`, the DejaVu font and `xz` of the build
  day: the host's up to 4.5, the buildroot's from 4.6 (up to 4.6 also the Wi-Fi board file, from the build day's
  `atheros-firmware`; from 4.7 the device writes it). A rebuilt earlier version is therefore not the installed
  package: compare a new RPM with the device's `rpm -q --dump`.
- From 4.6 the support spec builds from its sources. Step 30 packs `sp11-surface-support-<version>.tar.gz` (the
  payload's files, `grub-font-cell.py`, and `sp11.env`, `sp11-modem.env` and `sp11-lcd.env` written from
  `sp11.conf`), renders the spec, builds the source RPM and rebuilds it in the target release's mock buildroot, as
  Copr builds it; the spec generates the font and the compressed topology in `%build` (in 4.6 the board file too),
  installs every file and runs the syntax checks in `%check`. Without mock on the host (the workflow's verify job, a
  Fedora 45 container) step 30 builds with `rpmbuild`, which wants the spec's build requirements. It reads no
  `build/hardware.env`.
- 2026-12-01, 4.6: the mock build's two packages equal 4.5's, built from the staged tree, in every file (size,
  digest, mode, owner, link target), scriptlet, trigger and dependency; a build with `rpmbuild` in a Fedora 45
  container with the verify job's tools gave the same files and the same inputs hash. Step 30 takes 13 s with the
  buildroot cached. The source RPM is `build/work/rpmbuild-sp11-surface-support/SRPMS/`'s. On the device 4.6
  went over 4.5 with `rpm -V` silent (`docs/verified.md`).
- `FIRMWARE_MSI` pins Microsoft's driver package by URL and checksum for step 32. Microsoft puts each release into
  the same directory and deletes the file before it: the archived download page names eight versions from 2025-03-31
  to 2026-10-30, 19 days to five months apart, and only the newest answers (2026-12-02). A release breaks the pin.
  The support RPM's helper reads the current file from that page instead (`FIRMWARE_PAGE`, which reaches it through
  `sp11.env`: a new page address is a new support version).
- Kernel revision pins: `KERNEL_SP11_REV_SHA256` in `sp11.conf` pins each revision's content (`kernel_rev_sha256`
  over the revision number, the effective `kernel-local` lines, the base commit and the gitlink); step 20 dies when
  either differs from the pin and prints the value to set after a bump.
- `IIO_SENSOR_PROXY_SRPM` pins the iio-sensor-proxy source RPM by URL and checksum, like the kernel's, to Koji's
  unsigned copy (Koji drops superseded builds' signed copies; the payloads are equal); a newer build changes the
  pin, then the template and its spec pin.
- `LIBDISPLAY_INFO_SRPM` and `LIBDISPLAY_INFO_STOCK_RPM` pin libdisplay-info's source RPM and Fedora's binary RPM
  of that build the same way (the binary's payload equals the Fedora-signed copy's, 2026-11-12);
  `LIBDISPLAY_INFO_BASE_SPEC_SHA256` pins Fedora's spec the template was derived from. A Fedora update of the
  package is taken over by all three pins and the template.
- Secure Boot: `SECUREBOOT_STUB_SRPM` pins systemd's source RPM by URL and checksum. `SECUREBOOT_STUB_RELEASE` is
  the stub build's release (its patch and spec template), `SECUREBOOT_IMAGE_RELEASE` the add-on's (its template).
  The add-on's input hash holds the stub's inputs, the `kernel-core` RPM's checksum, the device tree's name and
  the certificate's checksum, not the signature: `sbsign` records the signing time. The key directory
  (`SECUREBOOT_KEY_DIR`, `sp11-secureboot/` of the checkout) is ignored by git, the key in it encrypted: signing
  needs a terminal for its passphrase. The kernel channel's signing job takes the key, still encrypted, and its
  passphrase from the secrets of the GitHub environment `kernel-signing` (Kernel channels).

Cache checks: steps 20, 25, 30, 40, 45 and 47 skip when the cached RPM matches, so a bump or a release switch
rebuilds; `build_rpm`, `mock_rebuild` and `mock_rebuild_family` delete older RPMs of the same name, so
`build/rpms/` holds one release's set. For steps 20, 25, 30, 45 and 47 the cached RPM may be Copr's, put there by
step 12 (Download step).

| Step | The cached RPM matches on                                                                          |
|------|----------------------------------------------------------------------------------------------------|
| 20   | the `kernel-core` RPM's version-release-arch against the configured uname, Fedora release included |
| 25   | the stub's and the add-on's version-release; the add-on's package checks run again                 |
| 30   | the support RPM's `%{VERSION}` and the `.fc<release>` dist tag                                     |
| 40   | iptsd's version-release and commit                                                                 |
| 45   | the sensors chain's version-release                                                                |
| 47   | libdisplay-info's version-release; the cached RPM's package checks run again                       |

## Caches and build details

- The support spec sets `debug_package` to nil: its packages hold no binary, and rpm stops at an empty list of
  debug sources.
- Step 10 honours `FORCE=1` only for the dnf-downloaded cache `build/cache/rpm-deps/f<release>`; checksum-pinned
  downloads are never re-fetched. It fetches Fedora's systemd source RPM, the boot stub's source (19 MB), on every
  host, with or without a signing key: the download is small and its pin is checked.
- Step 32 runs Fedora's `qcom-firmware-extract` (pinned in `sp11.conf` by URL and checksum) unmodified in
  bubblewrap. It stands in for what only the device has: the model from the SP11 kernel's device tree, `lsblk`
  with an NTFS partition, and `mount`, `umount`, `dislocker` and `dracut` as no-ops. The tool's `rpm` copies the
  package out, and its `rpmbuild` gets `--target aarch64`. The package is versioned by its build date, as on a
  device, and step 32 replaces the older one in `build/rpms/`. Its output equals the device's run line for line
  (2026-11-30). On the LCD model the package lacks the 8380 zap shader and video image, which `sp11-surface-lcd`
  links to Fedora's, and step 32 does not ask for them (`docs/lcd.md`).
- Without Windows' DriverStore under `WINDOWS_ROOT`, step 32 downloads Microsoft's driver package for the Surface
  Pro 11 (`FIRMWARE_MSI`) and unpacks it with `msiextract` for the tool's `-d`, for the LCD model without the 8380
  shader and video image, as the device's helper does (`docs/hardware.md`, Firmware). The package equalled the one
  from the DriverStore in every file (2026-12-02, 12 files); unpacking takes about 6 s. Step 10 does not fetch it:
  the verify job, which has no Windows either, takes a stand-in of the package.
- Step 50 caches the extracted live image as `build/work/iso/live.erofs`, keyed to its source ISO by the
  `live.erofs.source` stamp, and asserts the root's `VERSION_ID` equals `FEDORA_RELEASE`. The root itself is
  extracted afresh on every run, so the result depends only on the inputs.
- `fetch()` in `lib.sh` resumes into `DEST.part` across attempts; curl's own `--retry` restarts from byte zero and
  never gets a multi-GB ISO through a mirror that drops transfers.

## Host

- WSL2 Fedora 45 aarch64 on the Surface itself (12 cores, 11 GiB RAM), passwordless sudo, Windows at `/mnt/c`;
  `powershell.exe` interop serves the hardware detection and the registry export. The host's release matters only to
  step 40: with host and target both 45, `IPTSD_BUILD_MODE=auto` builds `sp11-iptsd` on the host; the kernel, the
  sensors chain and libdisplay-info build in mock when step 12 found no build of them at Copr (Download step).
- No Docker: the kernel and the cross-release packages build in mock buildroots of the target release; the
  kernel's root needs about 40 GiB on the same disk, hence the 80 GiB check in step 00.
- `00-setup-host.sh` installs every tool, even those the stock WSL image lacks; its checks before the install
  use none of them (the stock Fedora 45 WSL image has no gawk, 2026-11-04).
- mock refuses an ordinary user outside the `mock` group. Step 00 adds the membership, which takes effect in a new
  login (`wsl.exe --shutdown`, or `newgrp mock`); until then `lib.sh` runs mock through `sudo`.
- A long build must outlive the Claude Code session that starts it: run it under `setsid nohup`, watch its log.

## Shell pitfalls

- `grep -q` at the end of a pipeline fails spuriously under `pipefail` (SIGPIPE); use `grep ... >/dev/null`.
- Under `set -e -o pipefail`, `var=$(ls pattern | head -1)` exits the script silently when the glob does not
  match, like any `var=$(... | ...)` with a failing member (`grep` on no match, `find` on a missing directory);
  append `|| true` inside the substitution.
- A shallow submodule: `git fetch --depth=N <repo> <commit>` fetches just that history, and `git fetch` takes a
  full commit id or a ref, never an abbreviated id. A plain `git fetch` or `git submodule update --checkout` in
  `linux-sp11` pulls the fork's whole history for a commit it lacks (step 10 and `.gitmodules` keep that out).
- `bash -n A B C` parses only `A`; syntax-check files one at a time.
- `rpm2cpio` names the files `./usr/...`: `cpio -i` with a pattern that lacks the `./` extracts nothing and exits 0.
- A directory made with `as_root` belongs to root: what the script's own shell writes (a redirect's log, a probe's
  tree) goes into a directory the user made (steps 35 and 36).
- In a chroot's tree, absolute link targets and users only the chroot knows resolve only inside it: test them with
  the chroot's own tools (step 46).
- `git apply` inside a git repository takes the patch's paths from the repository's top; step 48 takes the test
  EDID out of its patch in a repository of its own.
- `sh -c 'kill -0 ""'` exits 0 (bash as `sh`, 2026-12-03), `bash -c` exits 1: a unit's `ExecStop=` that waits on
  `$MAINPID`, empty once the main process has ended, tests it for emptiness first.
- `grep -v -q PATTERN FILE` cannot assert absence; use `! grep -q`.
- `findmnt -R DIR` lists submounts only when DIR itself is a mount point; `mounts_under` in `lib.sh` matches the
  target prefix instead (steps 50 and 60 refuse to `rm -rf` a tree with mounts below it).
- `pkill -f PATTERN` also kills the shell whose command line contains PATTERN; stop a build by PID (`sudo kill`
  for mock's root processes).
- Fedora's `kernel.spec` applies patches with `git apply`, which refuses the fuzz and off-by-one hunk counts GNU
  `patch` accepts: test a patch set with `git apply` on a copy of the Fedora source (`patch --dry-run` of a
  concatenated series fails spuriously when later patches build on earlier ones).
