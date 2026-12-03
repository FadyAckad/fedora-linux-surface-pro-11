# LCD model (X1P64100)
The Surface Pro 11's LCD model: how the build tells it from the OLED models, the package `sp11-surface-lcd` the
support RPM's spec builds for it, and what the owners of two LCD units reported. The project has no LCD unit: a
fact marked "reported" comes from those owners (issue 2, pull request 4) and was not seen on the tested unit
(`docs/hardware.md`); the rest was checked on the host. Its kernel patches: `docs/kernel-patches.md` (0114 to 0117).

## Identity

- Product `Microsoft Surface Pro, 11th Edition` and SKU `Surface_Pro_11th_Edition_2076`, the strings of the
  non-5G OLED model, with the X1P64100 (Snapdragon X Plus, ten cores) and an LG Display (`LGD`) LCD, 2880x1920
  (reported).
- `dtb_for_hardware` in `scripts/lib.sh` picks the tree by chip and panel maker (`SP11_SOC_*`, `SP11_PANEL_*` in
  `sp11.conf`), then by SKU: the X1P64100 with `LGD` takes `qcom/x1p64100-microsoft-denali.dtb`, the X1E80100 with
  `SDC` an OLED tree, any other pairing stops step 05, whose self-test covers both OLED SKUs and the LCD.
- A `hardware.env` that holds only the SKU, as the kernel workflow's signing job writes it, counts as an OLED
  unit's.

## Device tree

- `qcom/x1p64100-microsoft-denali.dtb` (7.3.6 revision 2): model `Microsoft Surface Pro 11th Edition (LCD)`,
  compatible `microsoft,denali-lcd microsoft,denali qcom,x1p64100 qcom,x1e80100`, ten CPU nodes (the OLED tree has
  twelve), an `edp-panel` with a `pwm-backlight` on the PMK8550's PWM, which the OLED trees keep disabled, and the
  six Denali firmware files the OLED trees request. Step 20 checks its compatible and its zap shader with theirs.
- Without patches 0114 to 0117 the panel kept full brightness whatever the kernel's DPCD AUX backlight was set to,
  PSCI refused CPUs 7 and 11, and the firmware's frequency tables of clusters 1 and 2, made only of boost entries,
  left six cores without a cpufreq policy (reported, 2026-11-24).

## The package

- `sp11-surface-lcd` (support 4.10) comes from the support RPM's spec like `sp11-surface-modem`, requires
  `sp11-surface-support` of its version and conflicts with the modem package. It holds `/etc/sp11/sp11-lcd.env`,
  which names the LCD tree for `sp11-grub-defaults`, two firmware links and `91-sp11-lcd.conf`, a dracut policy.
- Firmware: the LCD unit's Windows has the DSP files and `qcdxkmsucpurwa.mbn`, but no 8380 zap shader and no video
  image (reported from what Fedora's `qcom-firmware-extract` copied up to support 4.10). The secure world refused
  the purwa shader with `-EINVAL` when a tree requested it, and the GPU stayed off (reported, issue 2).
- The package links the two names outside `updates/`, in `/usr/lib/firmware/qcom/x1e80100/microsoft/Denali/`, to the
  Qualcomm-signed copies in Fedora's `qcom-firmware`: `../../dell/xps13-9345/qcdxkmsuc8380.mbn.xz` (12088 bytes
  unpacked, sha256 `585f6749…`) and `../../LENOVO/21N1/qcvss8380.mbn.xz` (2314856 bytes, `71180840…`), the same in
  the live image's 20260916 build and in 20261124. The kernel tries every directory for the plain name, then for
  `.xz`, with `updates/` first: a copy there takes precedence.
- From 4.11 the support RPM's helper takes the four DSP files only, from Windows or from Microsoft's driver package,
  whose 8380 shader (12088 bytes, `c89711a6…`) and video image (2323048 bytes, `2e37684e…`) are not Fedora's;
  without Windows step 32 deletes the two from the package before the tool runs. So the links keep reaching
  `qcom-firmware` (`docs/hardware.md`, Firmware).
- The panel's driver (`panel-edp`) waits for its backlight, `pwm_bl` on the PWM of `leds-qcom-lpg`: without them in
  the initramfs the panel stayed dark until the root was mounted, with no boot splash and no LUKS passphrase prompt
  (reported). `91-sp11-lcd.conf` adds the three drivers and the two links; dracut takes the links' targets along.
- After a first install on a running system its scriptlets rebuild every initramfs (`dracut --regenerate-all`), and
  on install or erase `sp11-grub-defaults` moves the boot entries' tree, as the modem package's do.
- `sp11-sensors` keeps its payload in the OLED models' directory (`docs/sensors.md`, sp11-sensors); the LCD's
  digitizer is `045E:0C80`, which `sp11-iptsd`'s rule and `sp11-diag` take (`docs/hardware.md`, Pen).
- No signed boot image: Copr's image carries the 5G tree, and step 12 takes it only for the tree it was built with.
- On the tested 5G unit (2026-12-02): the upgrade from 4.9 to 4.10 left `GRUB_DEVICETREE`, every boot entry's tree
  and `grub.cfg` as they were, and dnf refused `sp11-surface-lcd` next to `sp11-surface-modem`.

## On the host

- 2026-12-02, support 4.10 with an LCD `hardware.env` of placeholder values: step 32, on a copy of this unit's
  DriverStore with the DSP packages and the two purwa files only, gave a firmware package of ten files without the
  8380 shader or video image; steps 35 and 36 took the LCD set, its two links reached `qcom-firmware`'s files, and
  the 7.3.6 revision 2 boot entry followed the add-ons to the LCD tree and back. An initramfs built after the set's
  install held the three drivers, the two links and their targets.
- 2026-12-02 and 03, support 4.11: from Microsoft's driver package step 32 built the same ten files, without the
  8380 shader and video image. With an LCD `sp11-lcd.env` the helper wrote the four DSP files, from an NTFS image
  without the GPU driver's folder and from the package, equal to the tool's.

## Reported by owners of LCD units

- First unit (issue 2 and pull request 4, 2026-11-16 to 11-20; an image of their own with kernel 7.3.3 revision 5,
  support 3.11 and the 8380 shader added by hand): GPU acceleration (`glxinfo -B`: `freedreno`, `Accelerated:
  yes`), HDR, the touchscreen's device, the pen, keyboard and touchpad, tablet mode, auto-rotation, the four
  sensors and automatic brightness, speakers, the microphone, the front, rear and IR camera streams, Wi-Fi,
  Bluetooth, the battery, four deep sleeps, power profiles, USB-C charging and data. No hardware video: that tree
  had no video codec.
- Second unit (pull request 4, 2026-11-24): an image built from pull request 4's branch, with the changes now in
  0114 to 0117 and in `sp11-surface-lcd` added after the install: the brightness slider and keys, automatic
  brightness, frequency scaling on all three clusters, and H.264 and H.265 hardware encoding and decoding (1080p30
  at about 185 frames/s, 300-frame round trips).
- IR face login and the NPU are not covered, as on the OLED models.

## Open

- No LCD unit has reported support 4.10 or an image built since.

## History

- 2026-12-02: the LCD model in the build and `sp11-surface-lcd` (support 4.10), from pull request 4 and its
  follow-up. Its round on the tested 5G unit: that unit's tree kept, the LCD package refused.
- 2026-12-03: support 4.11's own helper takes the LCD model's four DSP files only, from Windows or Microsoft's
  driver package; step 32 leaves out the package's 8380 files.
