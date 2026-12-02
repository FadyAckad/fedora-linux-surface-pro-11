# Layout

What each file and directory of the repository is. The build tree's caches and outputs are described in
[`docs/pipeline.md`](../pipeline.md).

- `sp11.conf`: versions (the support RPM's is `VERSION=` in `scripts/30-build-support-rpm.sh`), URLs, regexes,
  boot policy and the content pins.
- `scripts/`: the numbered pipeline steps, `lib.sh` (helpers), `build-all.sh` and the pairing export (`70`). For
  the sensors stack, `45`/`46` build and verify its RPMs inside `build-all.sh`, and `75` exports this unit's
  registry from Windows, once, outside the pipeline. `47`/`48` build and verify the `libdisplay-info` RPM that
  HDR needs. `25`/`26` build and verify the signed boot image for Secure Boot, on a host with a signing key.
  `grub-font-cell.py` is the support RPM's build helper for GRUB's font. `kernel-channel.sh` builds the kernel on
  Copr, run by
  the workflow in `.github/workflows/kernel.yml`, whose verify job takes its stand-ins for a unit's data from
  `.github/kernel-verify-standins.sh` ([`docs/pipeline.md`](../pipeline.md), Kernel channels).
  `support-channel.sh` builds the support RPM there too, run by `.github/workflows/support.yml`
  ([`docs/pipeline.md`](../pipeline.md), Support channel); `packages-channel.sh` builds `hexagonrpc`, `libssc`,
  `iio-sensor-proxy` and `libdisplay-info` in projects of their own, run by `.github/workflows/packages.yml`
  ([`docs/pipeline.md`](../pipeline.md), Packages channel); `copr-lib.sh` is what the three channel scripts
  share. `12` downloads those packages for the pipeline, so that it does not build them again
  ([`docs/pipeline.md`](../pipeline.md), Download step).
- `rpm/`: spec templates for `sp11-surface-support` (with `sp11-surface-modem` and `sp11-surface-lcd`),
  `sp11-iptsd`, the sensors stack (`hexagonrpc`, `libssc`, `iio-sensor-proxy`, `sp11-sensors`), `libdisplay-info`,
  and the Secure Boot stub and signed image (`sp11-secureboot-stub`, `sp11-kernel-secureboot`). The kernel uses
  Fedora's own `kernel.spec`.
- `payload/`: the payload of the support RPM, of `sp11-surface-modem`, the package for the model with 5G (the
  modem's udev rule `77-sp11-modem.rules` and the GNSS feed `sp11-gnss*`), and of `sp11-surface-lcd`, the LCD
  model's (`91-sp11-lcd.conf`), the kernel's configuration additions (`payload/kernel-local`) and the README inside
  the ISO. `payload/sensors/` holds the files and helper scripts of `sp11-sensors`, hexagonrpc's sysusers entry and
  udev rule, the patches of `libssc` and `iio-sensor-proxy`, and `sp11-sam-posture`, an unpackaged probe of the
  Surface Aggregator's cover and posture state. `payload/camera/` holds `sp11-camera-probe`, an unpackaged
  measurement of the cameras' raw output. `payload/display/` holds the upstream patches of `libdisplay-info` and
  `sp11-display-probe`, an unpackaged, read-only report of the display path. `payload/iptsd/` holds the pen
  daemon's sleep hook and the udev rule and tablet file by which libwacom identifies the pen. The dnf overrides
  `90-sp11-kernel.repo` and `91-sp11-kernel-copr.repo` keep Fedora's stock kernels off a system and let the SP11
  kernel's Copr projects offer theirs.
  `payload/secureboot/` holds the patch of the Secure Boot stub;
  `sp11-secureboot-theme` draws the menu shown while Secure Boot is on.
- `images/`: the README's screenshot.
- `LICENSE`: GPL-3.0-or-later for the repository's content (see [`docs/guide/credits.md`](credits.md)).
- `CLAUDE.md`: entry point of the working notes (the index of `docs/`, rules for every session, references).
- `docs/`: the working notes by topic, indexed in `docs/README.md` (`pipeline.md`, `hardware.md`, `lcd.md`,
  `sleep.md`, `kernel.md`, `kernel-patches.md`, `fedora-media.md`, `secure-boot.md`, `sensors.md`, `tablet-mode.md`,
  `modem.md`, `gnss.md`, `camera.md`, `display.md`, `verified.md`). They hold verified facts about the hardware, the
  Fedora media and the pipeline, its pitfalls, and what has been confirmed on the device, by date. `docs/guide/`:
  the user guides the README links to, starting with `overview.md`.
- `.claude/skills/`: the update to a new Fedora kernel, the hand-off standard and the documentation standard
  with its validator, as Claude Code skills.
- `.gitattributes`: LF line endings for every file; the payload scripts break with CRLF.
- `build/`: caches, work trees, RPMs and output ISOs (git-ignored). `build/hardware.env`, `build/bt-pairings/`
  and `build/sensors/` hold your unit's identity, pairing keys and sensor calibration; keep them private.
