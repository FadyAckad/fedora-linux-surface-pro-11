# Kernel update: hand-off

The folder (location and naming in `CLAUDE.local.md`) holds the five `KERNEL_PKGS` RPMs of the new uname with a
`.sha256` each (`sha256sum <rpm> > <rpm>.sha256`), with them `sp11-kernel-secureboot-<new>-*.rpm` when step 25
built it (the device step 3 then names it in the same `dnf install`, and `sp11-secureboot status` after it shows
the new kernel `ready`), `sp11-dsp-ping.py` from this skill's directory, the series as
`sp11-<new>-series.tar.gz` (`git format-patch --no-signature v<new>..<head>`, packed without a directory), and the
three files below. Before handing over, apply the tarball with `git am` onto `v<new>` in a throwaway clone
(`git clone --shared --no-checkout linux-sp11`, detached at the tag's commit, signing off): 58 commits and one
whitespace warning for 7.2.7 (74 commits since revision 9, 88 at 7.3.3), and the rehearsal's tree.
With the kernel channel (`docs/pipeline.md`, Kernel channels) the folder holds neither the RPMs nor the series:
the fork steps ran before the build, and the device steps 1 to 3 below become: the checksums, `/boot`'s room,
then once support 3.24 or later and `sudo dnf copr enable <owner>/sp11-kernel-beta`, a `dnf list` of
`kernel-core` and `sp11-kernel-secureboot` (the beta project's rows, no Fedora kernel), and the new revision's
five packages and `sp11-kernel-secureboot` installed by name from the project, whose key dnf asks to import
once (7.3.6 revision 1, `build/handoff/sp11-kernel-7.3.6-rev1-copr-2026-11-29/`). The list and the install take
`--refresh`: dnf5 keeps the project's metadata 48 hours, and revision 2's round, the day after revision 1's, found
no revision 2 without it. With three kernels installed, the install's own transaction removes the oldest, never
the running one, and its image with it, which requires that `kernel-core`: the install step expects its five
packages under `Removing:` and its image under `Removing dependent packages:` (7.3.8 revision 1,
`build/handoff/sp11-kernel-7.3.8-rev1-copr-2026-12-07-results/`, where the removal by name was skipped). Since
support 4.13 the TPM key is bound to PCR 9, so the new revision's first start asks for the disk's passphrase.
From support 4.14 `sp11-tpm-reenroll.service` enrolls the key again in that start: the steps read its journal
lines (`docs/guide/secure-boot.md`, Kernel updates) and expect no prompt in the start after.
From 2026-12-02 the image is built in a project of its own, `<owner>/sp11-kernel-5g-secureboot-beta`
(`docs/pipeline.md`, Kernel channels): a unit with Secure Boot on enables it once as well, before the list, and
the image's row then comes from it. Its first round (`build/handoff/sp11-image-repository-2026-12-02/`) enabled it
under the two installed 7.3.6 images: Copr's notice and question, then `dnf list` with both installed and offered
as `.aarch64` and `.src` rows. Install the new image by name: `dnf upgrade sp11-kernel-secureboot` offers to
reinstall an installed image the project holds as a rebuild (revision 1's there; `docs/pipeline.md`, Kernel
channels).

The folder, `README.txt` and the steps files follow the hand-off standard
([sp11-handoff](../sp11-handoff/SKILL.md)): a `#` title with topic, version and date; an intro (what changed, what
was verified off-hardware, what can break, the way back); numbered steps with one command per fenced `bash` block
and an `Expected:` after it; a closing line naming what to send back. The kernel's own conventions follow. Commands
are the ones earlier rounds ran on the device; expected lines come from the previous round's returned output (its
`sp11-diag` file has the kernel log), because a line the code prints under some condition may never appear on the
device. Placeholders: `<abi>` the new uname (`7.2.7-300.sp11.5.fc45.aarch64`), `<prev-abi>` the installed
revision's, `<new>`, `<rev>`, `<date>`, `<tree>`, `<n>` the series' commit count, `<folder>` the hand-off folder's
Windows path in WSL.

## `sp11-<new>-rev<rev>-steps.md` (on Fedora)

Cover, in this order, and keep the commands exactly as below:

1. `sha256sum -c *.sha256` — every file `OK`.
2. `df -h /boot` — at least 250M in `Avail` (each SP11 kernel takes about 212 MB there on 7.3, 195 MB on 7.2);
   otherwise stop.
3. `sudo dnf install ./kernel{,-core,-modules-core,-modules,-modules-extra}-<abi>.rpm` — five packages next to
   `<prev-abi>`, dracut runs, no error line.
4. `sudo sh -c 'grep -hE "^(title|devicetree|options)" /boot/loader/entries/*-<abi>.conf'` and
   `sudo grub2-editenv list` — `devicetree /dtb-<abi>/qcom/x1e80100-microsoft-denali-oled-5g.dtb` on the 5G SKU
   (`x1e80100-microsoft-denali-oled.dtb` on the others), the SP11 arguments (possibly followed by `$tuned_params`),
   `saved_entry` ending in `<abi>`.
5. After a reboot and 3 minutes: `uname -r`, `cat /proc/cmdline`, `getenforce` — `<abi>`, the SP11 arguments,
   `Enforcing`.
6. Speakers, with Bluetooth audio disconnected:
   `pw-play /usr/share/sounds/freedesktop/stereo/audio-channel-front-left.oga`, the same with `front-right`, then
   `sudo journalctl -k -b --no-pager | grep -E 'SP11 speaker playback stream|PA fault|All ports busy'` — the voice
   from the matching speaker; two `SP11 speaker playback stream: rate=48000 ports=3 direction=sink` lines, one per
   amplifier, each time playback starts; no `PA fault`, no `All ports busy`. (Up to support 4.2, on ooaklee's
   topology: `SP11 stage SP/SPVI enabled with VI+CPS feedback accepted` lines and no `feedback incomplete`.)
7. Microphone: `pw-record /tmp/mic-test.wav` (speak five seconds, Ctrl+C), `pw-play /tmp/mic-test.wav`.
8. Touch and pen: `sudo journalctl -k -b --no-pager | grep 'SP11: '` — among others
   `SP11: accepting protocol 9 as QSPI controller` and `SP11: QSPI using GPI DMA descriptor mode`; by hand: touch,
   two-finger scrolling, pen inking.
9. DSPs: `ls -l /dev/fastrpc-*`, `sudo timeout 20 python3 ./sp11-dsp-ping.py 10 1` and `... 5 1` —
   `/dev/fastrpc-adsp` and `/dev/fastrpc-cdsp`; both `answered`.
10. Crypto engine (disabled since 7.3.3 revision 1): `cat /proc/device-tree/soc@0/crypto@1dfa000/status; echo;
    grep -c -- '-qce' /proc/crypto` — `disabled`, `0`. (Up to 7.2.15: `grep -E '^driver +: .*-qce$' /proc/crypto`
    listed `sha256-qce` and `hmac-sha256-qce`, nothing with `aes`, and the kernel log had no
    `self-tests ... failed`.)
11. Cameras, as your user with no application using a camera (`cam` from `libcamera-tools`): `cam -l`, then
    `F=$(cam -l 2>/dev/null | sed -n 's/^\([0-9]*\): .*camera@1a)$/\1/p'); echo "front=$F"`,
    `cam -c "$F" -C300 >/dev/null 2>&1 & sleep 4; cat /sys/class/leds/white:camera-indicator/brightness; wait` and
    `cat /sys/class/leds/white:camera-indicator/brightness` — `Internal front camera`, `Internal back camera` and
    `'vd55g0'`; a number; `1` while the capture runs, with the light next to the front camera on, and `0` after it.
    By hand: the front and the rear camera in GNOME Snapshot.
12. By hand: Wi-Fi, the Bluetooth keyboard and pen, battery, brightness, volume keys, keyboard and touchpad,
    rotation with the keyboard folded back, power modes; optional: an external display on USB-C.
13. Suspend from the Power menu, one minute, wake: display, touch, pen, keyboard, Wi-Fi, sound and both cameras in
    GNOME Snapshot as before.
14. `sudo /usr/libexec/sp11/sp11-diag ./sp11-diag-<new>-sp11.<rev>.txt` and
    `grep -A2 'state_synced' ./sp11-diag-<new>-sp11.<rev>.txt` — the file written; `no provider waits for
    sync_state`.
15. Second boot, 3 minutes: `ls -l /dev/fastrpc-cdsp`, `sudo timeout 20 python3 ./sp11-dsp-ping.py 10 1` —
    the node; `answered`.
16. Only if the revision misbehaves: boot `<prev-abi>` from the GRUB menu, then
    `sudo dnf remove kernel{,-core,-modules-core,-modules,-modules-extra}-<abi>`,
    `sudo grubby --set-default /boot/vmlinuz-<prev-abi>` and `sudo grubby --default-kernel` — five packages
    removed; `/boot/vmlinuz-<prev-abi>`.

Add a check for every patch the rebase adapted or added (for 7.2.7, step 6 covers the SoundWire fix and step 8 the
adapted SPI patch). Send back: the terminal output of the steps, `sp11-diag-<new>-sp11.<rev>.txt`, one line per
by-hand check. Compare its `recent journal errors` section with the previous round's.

## `sp11-fork-<new>-steps.md` (in WSL, after the device test; with the kernel channel before the build)

Intro: the series sits in the checkout's submodule `linux-sp11` exactly as built (authors and dates kept, unsigned,
the maintainer's own new patches without a sign-off); the steps sign it in place and push the new branch, with no
clone of the fork; the pushed head's tree must be `<tree>`, so nothing is rebuilt. Steps (7.3.3 revision 1):

1. `cd <checkout>/linux-sp11 && git status --short | head -n 3; git rev-parse HEAD 'HEAD^{tree}';
   git rev-list --count <base commit>..HEAD` — no status line; the rehearsal head, `<tree>`, `<n>`.
2. `git rebase --exec 'git commit --amend --no-edit -S' <base commit>` — `Successfully rebased and updated detached
   HEAD.` (the signing key asks for its passphrase, once with the agent).
3. For each of the maintainer's own new patches (here the last): `git commit --amend -s -S --no-edit` and
   `git log -1 --format='%h %G? %an %s%n%b' | tail -n 3` — the subject with `G` and `Signed-off-by: ...` last.
4. `git rev-parse 'HEAD^{tree}'; git log --format=%G? <base commit>..HEAD | sort | uniq -c` — `<tree>`; `<n> G`.
5. `git push git@github.com:<fork>.git HEAD:refs/heads/sp11/<new> && git rev-parse HEAD` — `* [new branch]`; the
   head to pin. Fallback, should the shallow repository refuse to push: the tarball with `git am -S` (`-s` for the
   maintainer's own patches) onto `v<new>` in a clone of the fork, then the same push.

Send back: the output, and the head commit.

## `README.txt`

Three to five lines: the revision, the kernel it is based on and that no intermediate version is needed, what
changed that the device test must watch, the fallback kernel; then the order: the device steps first, the fork steps
once they passed.
