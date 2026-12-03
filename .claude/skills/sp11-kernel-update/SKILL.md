---
name: sp11-kernel-update
description: Move the Surface Pro 11 kernel to a newer Fedora kernel release. Pins Fedora's source RPM and stock kernel-core, rebases the SP11 patch set of the kernel fork onto the new stable tag in a scratch clone, reviews and compile-checks the result, builds and verifies the next KERNEL_SP11_REV, hands it over for a device test, and re-pins the fork branch the maintainer pushes.
when_to_use: The maintainer asks to update the SP11 kernel to a newer Fedora kernel ("Fedora's kernel is at 7.2.8, update the SP11 kernel", "rebase the patch set onto 7.2.9"), or asks whether an intermediate stable version is needed first.
argument-hint: "[new Fedora kernel version, e.g. 7.2.8]"
---

# Update the SP11 kernel to a new Fedora kernel

Target version: $ARGUMENTS (none given: the newest `stable` Fedora kernel for `FEDORA_RELEASE`).

The result is the next SP11 kernel revision: Fedora's kernel source RPM of the new version, rebuilt with the SP11
patch set rebased onto the matching stable tag (branch `sp11/<new>` of the kernel fork) and `payload/kernel-local`.
Background and lessons: `docs/kernel.md` (Revisions; Rebase to a new Fedora kernel), the patch manifest
`docs/kernel-patches.md`, pins and caches in `docs/pipeline.md`. Every command of the steps below, with its
expected output: [reference.md](reference.md). Hand-off templates: [handoff.md](handoff.md).

## Rules

- Never commit, push or create a branch, in this repository or in the kernel fork. Rehearse the rebase in a scratch
  clone on a detached HEAD; the maintainer signs the series (in place in the submodule, or `git am` of the tarball),
  pushes `sp11/<new>` and commits this repository. Commits prepared for the maintainer carry no `Co-Authored-By`
  trailer. No full clone of the fork is made: the submodule and kernel.org's tags serve every step.
- Rebase straight from the pinned base to the new stable tag. A stable tag contains every earlier one of its series
  and Fedora's source RPM of a version is complete on its own, so an intermediate version brings the same conflicts
  plus a kernel nobody runs; build one only to bisect a regression the device test finds.
- A revision reaches the device only through a device test. `README.md`, `docs/guide/design.md`, the ISO name in
  `docs/guide/build.md` and `docs/verified.md` change after the test passed. The ISO is rebuilt only on request.
- Tracked files carry no per-unit identifiers or local paths (`CLAUDE.md`, Rules). The hand-off location and the
  maintainer's private working rules are in `CLAUDE.local.md`.

## 1. Target and inputs

1. Bodhi lists Fedora's kernel updates for `FEDORA_RELEASE`: take the version and release of the newest `stable`
   one, unless the maintainer named a version.
2. The stable tags of the pinned and the new version at kernel.org: the old one's id is `KERNEL_PATCH_BASE_COMMIT`,
   the new one's becomes it. Both come into the scratch clone (section 2) from kernel.org.
3. Download Fedora's source RPM and stock `kernel-core` from Koji into `build/cache/` (in a worktree, set up
   `build/` first, section 4), check them against Fedora's signed copies, and record the sha256 of the files the
   pipeline downloads.
4. Compare the old and new source RPMs: `kernel.spec` still has the local-build slots step 20 relies on, Fedora's
   `patch-<x.y>-redhat.patch` touches no file of the patch set but the three it shares since revision 6 (the
   media `Kconfig` and `Makefile`, `MAINTAINERS`), after which the series must still apply with `git apply` (Fedora
   adds an IMX471 driver next to the IMX681's entries), and Fedora's configuration changes (the stock
   `kernel-core` configurations) touch no symbol `kernel-local` sets.
5. Fedora's `linux-<new>.tar.xz` must be the new tag's tree (`docs/kernel.md` records this per version).

## 2. Rebase rehearsal

1. Scratch clone of the submodule `linux-sp11` (shared) under the checkout's git-ignored `build/rebase/` (not
   `/tmp`, a 6 GB tmpfs), with the identity of the maintainer's own patches, signing off, detached at the pinned
   commit (the `linux-sp11` gitlink; `KERNEL_PATCH_COMMIT` once `lib.sh` is sourced); the new tag fetched from
   kernel.org with `--shallow-exclude=v<old>`. That fetch cuts every history chain behind a merge of excluded
   history, so the surveys run in a second repository fetched by date (`--shallow-since`) into an empty one. A
   point release of the same series has no merge: the scratch clone serves the surveys once the stale shallow
   entry of the range's first commit is removed.
2. Survey first: the files the series touches, every stable commit of `v<old>..v<new>` that touches them and the
   release that brought it, and which SP11 patch each one meets.
3. `git rebase --empty=drop --onto v<new> v<old>`; commits whose content is upstream drop out by themselves.
4. A conflict: keep the SP11 behaviour in upstream's new form, `git add`, then `git rebase --continue`, which keeps
   the original author (a plain `git commit` records the current user as the author). Afterwards give every
   adapted commit an `[sp11: ...]` note after its trailers (amend on a detached checkout, re-stack the rest), and
   compare authors, dates and subjects with the old branch: only dropped and new commits may differ.
5. `git range-diff` of the two branches: review every changed pair; a patch listed as removed and added changed
   shape (partly upstream now).
6. A clean textual merge is not a correct one. Read every stable commit that touches an SP11 file next to the SP11
   code it meets: a removed label or function still referenced (7.2.6's `spi_geni_init()` lost `out_pm`), a changed
   check an SP11 path depends on (7.2.6's SoundWire `pn >= maxport` refused the CPS feedback port 13), new guards,
   runtime-PM or locking patterns, a macro the new base's headers now define (7.3's `geni-se.h`). Compare every
   touched file's tested change with its effective change on the new base: a patch "carried as validated" can
   revert upstream work it was extracted over (7.3.3: deleted tracepoints, the WSA macro's PM-clock conversion), and
   a fix the series carries in one form may have landed upstream in another (7.3.3: the DMIC divider, derived
   twice).
   Then scan the stable changes of the subsystems the SP11 relies on (list in reference.md) for behaviour changes
   and note what the device test has to cover.
7. A needed fix is a new commit at the end of the series: the maintainer as author, as with the POS switch; a
   kernel-style message (75 columns, `Fixes:`); `scripts/checkpatch.pl --strict` clean but for the missing
   `Signed-off-by`, which is the maintainer's to add.

## 3. Host compile check

Before the hour-long mock build: Fedora's new stock configuration plus `kernel-local` through `olddefconfig` (every
`kernel-local` line must survive), then every directory the series touches and all arm64 device trees, from clean
objects. No error, no warning; about two minutes on the 12-core WSL host.

## 4. Pins and build directory

1. `sp11.conf`: `KERNEL_FEDORA_VERSION`, `KERNEL_FEDORA_RELEASE`, a line in the `KERNEL_SRPM_SHA256` case table
   (and its `known:` list) and one in `KERNEL_STOCK_CORE_SHA256`'s, `KERNEL_PATCH_BASE_COMMIT` (the tag's commit)
   and `KERNEL_SP11_REV` 1 (it restarts with every Fedora kernel version). The submodule `linux-sp11` at the
   rehearsal head for now: fetched from the scratch clone with `--depth=<commits + 1>`, checked out, staged with
   `git add linux-sp11`, and `branch = sp11/<new>` in `.gitmodules`. Then `KERNEL_SP11_REV_SHA256` as
   `kernel_rev_sha256` prints it.
2. In a worktree `build/` starts empty: hard-link the main checkout's caches and `hardware.env` (steps 36, 25
   and 26 read it), copy its git pins, link the support RPM and, with a signing key, the Secure Boot stub, and
   hard-link its live root (`sudo cp -al`) for step 36. The kernel's mock root is shared by all checkouts: no
   other kernel build may run.

## 5. Build and verify

1. Step 10, which reads the submodule at the rehearsal head: `scripts/10-fetch-sources.sh`.
2. Step 20 detached (`setsid nohup`, 60 to 80 minutes); wait for its completion marker or the end of its process,
   not for error-looking lines in mock's `build.log`. Its checks on the packages must pass.
3. Step 36, with `SUPPORT_PREVIOUS_RPM` set to the current support RPM: the packages install next to the previous
   kernel in an overlay of the live root, the boot entry and default are right, and removing them brings the
   previous kernel back. Without that variable, when the live root already carries the current support RPM (after
   any ISO build), the menu check fails: the live root's menu is Fedora's own, and `20-grub.install`'s sync of
   `/etc/default/grub` never runs, because the SP11 plugin rewrites `/etc/kernel/cmdline` before it. A `FAIL` of
   `support_carries <name>`: a Denali tree of the new kernel asks for a firmware file the support packages do not
   carry; `payload/sp11-firmware-extract`'s list and the spec's `%ghost` entries take it in a new support version
   before the hand-off.
4. Beyond step 20: the source RPM's `linux-kernel-test.patch` holds the adapted and new code, the shipped modules
   carry the SP11 strings, the module list differs from the previous revision's only as Fedora's configuration
   explains.
5. On a host with the Secure Boot signing key (`docs/secure-boot.md`): step 25 builds the signed boot image's
   package for the new uname, and step 26 checks it with the support RPM. The key is encrypted and step 25 asks
   for its passphrase on a terminal, which the session has not: ask the maintainer to run
   `scripts/25-build-secureboot-rpms.sh` in WSL, then run step 26. In a worktree the key is the main
   checkout's: without `SECUREBOOT_KEY_DIR` step 25 finds none, builds nothing and ends with status 0
   (reference.md, section 5). A unit that runs with Secure Boot on starts the previous kernel until the new
   one's image is installed.
6. With the kernel channel (`docs/pipeline.md`, Kernel channels) Copr builds instead of items 2 and 5: the
   maintainer signs and pushes the fork branch first (handoff.md, the fork steps), the session pins the pushed
   head (section 8, items 1 and 2), the maintainer commits and pushes the branch `sp11-kernel-<new>`, and the
   build job builds in the beta project and runs step 20's checks; the signing job follows the maintainer's
   approval, and the verify job runs steps 36 and 26 on the beta projects' packages; the host runs neither.

## 6. Documents now

- `docs/kernel.md`: a row in the revision table, the tarball fact and the size of Fedora's own patch for the
  version in Sources and packages, what this rebase met in the rebase section.
- `docs/kernel-patches.md`: a row for the revision in the table of Where they come from (dropped, adapted and new
  patches; the fork head once pushed), the old-to-new map when the rebase renumbers, and the renumbered Contents
  table. Patch numbers are cited in the other notes as well (`docs/kernel.md`,
  `docs/hardware.md`, `docs/sleep.md`, `docs/sensors.md`, `docs/tablet-mode.md`, `docs/modem.md`,
  `docs/camera.md`).
- `docs/guide/new-release.md`: the default revision.
- Any other note whose facts the update changed; a new fact goes into its note first (`CLAUDE.md`).
- Lines of at most 116 columns with code spans whole; the MAC grep of `CLAUDE.md` before handing over.

## 7. Hand-off

A folder in the hand-off standard ([sp11-handoff](../sp11-handoff/SKILL.md); location in `CLAUDE.local.md`): the
five `KERNEL_PKGS` RPMs with a `.sha256` each (and the new kernel's `sp11-kernel-secureboot` when step 25 built it),
the device steps, the fork steps, the series as a tarball,
[sp11-dsp-ping.py](sp11-dsp-ping.py), `README.txt`. Templates, and what each device check covers, in
[handoff.md](handoff.md). Expected log lines come from the previous device round (the maintainer's returned
`sp11-diag` output), not from reading the code.
With the kernel channel the folder holds no kernel packages: the device steps take the revision and its image
from the beta projects, and their dnf lines come from the same commands run in an overlay of the live root
(reference.md, section 8).

## 8. After the device test and the push

1. The maintainer pushes `sp11/<new>` and sends its head; its tree must be the tested one, every commit signed, and
   authors, dates and messages those of the tested series (the maintainer's own patches plus a sign-off).
   A contributor's pull request on the fork can instead be merged on GitHub, with "Rebase and merge" only (7.3.5
   revision 4): its commits get new ids and stay unsigned, so the head is fetched and pinned anew. A merge commit
   stops step 10, which wants one patch per commit.
2. Pin that head: when the maintainer signed in place in this checkout's submodule, its HEAD already is the head
   (`git add linux-sp11`); otherwise fetch it from GitHub (`--depth=<commits + 1>`) and check it out first. Set
   `KERNEL_SP11_REV_SHA256` to the value `kernel_rev_sha256` prints and keep the revision number; step 10 and
   step 20 (accepts the cached packages, reruns its checks).
3. `README.md`, `docs/guide/design.md`, `docs/guide/build.md` and `docs/verified.md` from the device results; the
   pushed head in the revision's row of `docs/kernel-patches.md`.
   With the kernel channel items 1 and 2 come before the build (section 5, item 6); after the round the
   documents go into the branch, and the maintainer's pull request into `main` starts the promotion.
4. Ask whether the ISO should get the new kernel.
5. One commit message for the maintainer: an imperative subject of at most about 65 characters, one to three
   sentences; first check that the change set still applies onto the main checkout, which may have moved.

## Pitfalls

- `git commit` in the middle of a conflicted rebase makes the current user the author of the rebased commit.
- The submodule `linux-sp11` is shallow and `.gitmodules` keeps the generic submodule commands off it: fetch a
  head into it with `--depth=<commits + 1>` (a full commit id or a ref; `git fetch` rejects an abbreviated id). A
  plain `git fetch` or `git submodule update --checkout` there pulls the fork's whole history (5 GB).
- `pkill -f PATTERN` also kills the shell whose command line contains PATTERN: stop processes by PID.
- `git hash-object --stdin-paths` inside `build/` resolves paths against this repository: compare the tarball with
  `git archive` and `diff -r` instead.
- In a shallow clone a boundary commit has no parents: `git show` and `git blame` treat it as a root and print the
  whole tree (64 MB from one `git show`); check `git log -1 --format=%P` first, or read the commit in the
  date-fetched repository. `git log -- FILE` lists such roots as if they touched the file: `--min-parents=1`.
- Koji's `packages/` files are unsigned; the signed copies are under `data/signed/<key id>/`. rpm 6 keeps keys in a
  keystore, so `rpm --dbpath <dir> --import` followed by `-K` reports `NOKEY`: use `rpmkeys --root <dir>`.
- An interrupted compile check leaves objects whose warnings the next log lacks: delete the touched directories'
  objects and run it again.
- mock's `build.log` stays quiet while the kernel compiles, and bpftool's `-Wformat-security` probe prints an
  `error:` line that is not a failure.
- `rpm2cpio` names every file `./...`: `cpio` extracts nothing, silently, for a pattern without the `./`.
- A command piped into `tee` or `tail` reports their status, not its own: check `rc` before the pipe.
- Inside this checkout, `build/` included, `git apply` skips every path of a patch for an unpacked tree and
  reports success: set `GIT_CEILING_DIRECTORIES` to the tree's parent directory and prove the setup with a check
  that must fail (reference.md, section 2).
- Fedora's own patch can change a driver the series never touches: read the new entries of the source RPM's
  `Patchlist.changelog` (7.3.5 reverts a 7.3 change of the PCIe PHY driver).
- The Claude Code tool shell refuses `rm -rf` on a shell-variable path inside a `bash -c` script: start from a
  directory that does not exist yet, or remove by a literal absolute path in a command of its own.
