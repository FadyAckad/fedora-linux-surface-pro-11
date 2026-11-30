#!/usr/bin/bash
# Run the whole pipeline. Every step is idempotent; FORCE=1 rebuilds a step's outputs.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
# 35, 46 and 48 run last: they need the live root 50 extracts. On a tree that already has one, 30, 45 and 47 run
# them themselves as well. 45 needs this unit's sensor registry export (scripts/75-export-sensor-registry.sh, once).
# 25 builds the Secure Boot add-on of the kernel only on a host with the signing key and says so otherwise; its
# check, 26, needs a live root that carries another kernel than the one just built, so it is run by hand like 36.
for s in 00-setup-host 05-detect-hardware 10-fetch-sources 20-build-kernel 25-build-secureboot-rpms 30-build-support-rpm 32-build-firmware-rpm 40-build-iptsd-rpm 45-build-sensors-rpms 47-build-libdisplay-info-rpm 50-build-iso 35-verify-support-rpm 46-verify-sensors-rpms 48-verify-libdisplay-info-rpm; do
  printf '\n\033[1;32m==> %s\033[0m\n' "$s"
  "scripts/$s.sh"
done
