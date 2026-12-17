# License and credits

The license of this repository, and the origin and license of everything the build downloads, patches or copies.

The scripts, templates and documentation in this repository are licensed under the GNU General Public License,
version 3 or later (`LICENSE`). Everything third-party is downloaded and packaged at build time:

- Kernel: Fedora's `kernel` source RPM (GPL-2.0), rebuilt with the patch set. The patch set is the project's kernel
  fork, GPL-2.0 like the kernel; each commit names its author, and
  [`docs/kernel-patches.md`](../kernel-patches.md) lists them all. It was extracted from
  [ooaklee/linux_ms_dev_kit-sp11](https://github.com/ooaklee/linux_ms_dev_kit-sp11) (release v23): ooaklee's
  Surface Pro 11 work (the touchscreen and pen after x1e-nixos's QSPI port, the audio work of geocausa's
  SP11X1e-audio as ported by Leon Silcott, the device tree and the platform profile, with Justin White, Jérôme de
  Bretagne and Oliver White) and the X1E fixes that tree carries from
  [jglathe/linux_ms_dev_kit](https://github.com/jglathe/linux_ms_dev_kit) and upstream developers (Stephan Gerhold,
  Abel Vesa, Akhil P Oommen, Konrad Dybcio, Johan Hovold, Dale Whinham and others). Later revisions add battery
  fixes from lkarlslund/linux-x1e-t14s, deep-sleep changes from mainline 7.3 and GPU and Type-C fixes from their
  postings. ooaklee's releases are published through
  [ooaklee/linux-surface-pro-11-oe](https://github.com/ooaklee/linux-surface-pro-11-oe), which also provides the
  iptsd integration templates (MIT, `userspace/iptsd-sp11/LICENSE.integration`). It has no top-level license. Up
  to support 4.2 its FullIO audio topology and UCM files were used as well, and up to 4.3 its Bluetooth address
  helper `sp11-bt-set-addr.c`, which carries no license statement.
- Audio: the topology is linux-firmware's, from
  [linux-msm/audioreach-topology](https://github.com/linux-msm/audioreach-topology) (Dale Whinham;
  redistributable, `LICENCE.linaro`), and the UCM profile is
  [alsa-project/alsa-ucm-conf](https://github.com/alsa-project/alsa-ucm-conf)'s for the Surface Pro 11 (Dale
  Whinham, Srinivas Kandagatla; BSD-3-Clause). The speakers' correction filter repeats, as equaliser bands, the
  tuning filter of ooaklee's FullIO topology.
- Pen daemon: [linux-surface/iptsd](https://github.com/linux-surface/iptsd) (GPL-2.0-or-later and MIT),
  unmodified.
- Wi-Fi board data: one entry of `board-2.bin` from Fedora's `atheros-firmware`, copied out on the device.
- Bluetooth and Wi-Fi addresses: the layout, one and two below the UEFI variable `MacAddressEmulationAddress`,
  follows [linux-surface issue 2428](https://github.com/linux-surface/linux-surface/issues/2428) and the
  `surface-snapdragon-addresses` package of [omacom/omarchy-pkgs](https://github.com/omacom/omarchy-pkgs); no
  code of either is copied. The helper that sets the Bluetooth address, `sp11-bt-set-addr`, is this repository's
  and speaks the kernel's Bluetooth management interface as the kernel's `mgmt.h` lays it out.
- Sensors:
  - [linux-msm/hexagonrpc](https://github.com/linux-msm/hexagonrpc) (GPL-3.0-or-later), built from
    [this project's fork](https://github.com/FadyAckad/hexagonrpc), branch `sp11-sensors`: upstream plus seven
    commits (the sensor framework's registry writes, requests longer than 256 bytes, the registry's parent
    directory, the fixes those write paths needed, the refusal of relative paths that climb above their start,
    and the units in systemd's own directory), meant for upstream (hexagonrpc's issue #19 and pull request #21).
  - [DylanVanAssche/libssc](https://codeberg.org/DylanVanAssche/libssc) (GPL-3.0-or-later), with three of this
    project's patches to its synchronous API (`payload/sensors/libssc/`).
  - Fedora's `iio-sensor-proxy` source RPM (GPL-3.0-or-later), built with its SSC drivers and with this project's
    patch that stops the sensors while the system sleeps (`payload/sensors/iio-sensor-proxy/`).

  The approach follows [denisix/ubuntu-surface-pro-11](https://github.com/denisix/ubuntu-surface-pro-11). The
  sensor configuration and registry that `sp11-sensors` carries are proprietary Microsoft and Qualcomm files
  copied from your own Windows installation at build time, like the firmware below.
- Display (HDR): the kernel's DisplayPort HDR commits are Xilin Wu's series from the kernel mailing lists (GPL-2.0
  like the kernel; [`docs/kernel-patches.md`](../kernel-patches.md), 7.3.3 revision 3), and two display-driver
  commits of revision 4 are Dmitry Baryshkov's, from the same lists. Fedora's
  `libdisplay-info` source RPM (MIT) is rebuilt with eleven commits of its upstream,
  [emersion/libdisplay-info](https://gitlab.freedesktop.org/emersion/libdisplay-info), by Simon Ser
  (`payload/display/libdisplay-info/`).
- GPS (5G SKU): the 5G device tree follows the PCIe 5 wiring of Qualcomm's reference design in the kernel
  (`x1-crd.dtsi`), as Windows' ACPI tables describe it. `sp11-gnss` speaks the modem's location service from the
  message layouts of Qualcomm's LOC interface, `location_service_v02.h` in the open `loc_api_v02` sources (The
  Linux Foundation and Qualcomm Innovation Center, BSD-3-Clause); no code of it is copied. GeoClue is Fedora's
  package, unmodified, with a configuration drop-in.
- Cameras: the kernel's camera commits come from
  [turbineBMW/surface-pro-11-linux](https://github.com/turbineBMW/surface-pro-11-linux) (GPL-2.0 like the kernel),
  with Leon Silcott's IMX681 exposure fix. Its VD55G0 driver is STMicroelectronics' GPL driver. Its provenance
  record, carried in the kernel as `Documentation/driver-api/media/sp11-camera-provenance.rst`, names every other
  source. libcamera is Fedora's package, unmodified.
- Base media: Fedora Workstation or KDE Plasma Desktop live images, or a spin (`FEDORA_EDITION`). Bring-up notes:
  rjindael/fedora-surface-pro-11.
- ADSP/CDSP/GPU firmware: proprietary Qualcomm and Microsoft files that the support RPM copies from your own Windows
  installation on the device (for the ISO, Fedora's `qcom-firmware-extract` on the build host) or, without Windows,
  from Microsoft's driver and firmware package for the Surface Pro 11 (Download Center 106119), which the device
  downloads; its licence terms allow one copy on your device and forbid publishing it. Never part of this repository
  or its packages; see [Status and scope](../../README.md#status-and-scope).
- LCD model: the build's support for it comes from Navi Singh's pull request 4 and Openanonwriter's additions to it,
  its kernel patches from Dale Whinham, Friedrich Schrödter and Openanonwriter
  ([`docs/kernel-patches.md`](../kernel-patches.md)). Its GPU shader and video firmware are Qualcomm's files in
  Fedora's `qcom-firmware` (linux-firmware's copies for the Dell XPS 13 9345 and the Lenovo ThinkPad T14s), which
  `sp11-surface-lcd` links to.

Upstream files modified during the build, with changes that are not upstream:

- the Surface Pro 11 UCM profile, carried in `payload/sp11-ucm-*.conf`: the amplifier gain is written as 6, and
  the Speaker device names no hardware volume control ([`docs/hardware.md`](../hardware.md), Audio);
- in the kernel, everything the SP11 patch set changes; [`docs/kernel-patches.md`](../kernel-patches.md) lists
  where each patch comes from.
