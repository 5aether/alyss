#!/usr/bin/env bash
# Remove package manager state that should not ship in the image.
set -euo pipefail

rm -rf /var/cache/dnf /var/cache/libdnf5 /var/log/dnf5.log* /var/log/hawkey.log*
# /run is a runtime tmpfs; drop files package scriptlets left there during the build.
rm -rf /run/dnf /run/openvpn-client /run/openvpn-server /run/selinux-policy
