#!/usr/bin/bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
for s in 00-setup-host 05-detect-hardware 10-fetch-sources 12-fetch-copr-rpms 20-build-kernel 25-build-secureboot-rpms 30-build-support-rpm 32-build-firmware-rpm 40-build-iptsd-rpm 45-build-sensors-rpms 47-build-libdisplay-info-rpm 50-build-iso 35-verify-support-rpm 46-verify-sensors-rpms 48-verify-libdisplay-info-rpm; do
  printf '\n\033[1;32m==> %s\033[0m\n' "$s"
  "scripts/$s.sh"
done
