#!/usr/bin/env bash
# Remove package manager cache and logs so they do not stay in the image.
set -euo pipefail

rm -rf /var/cache/dnf /var/cache/libdnf5 /var/log/dnf5.log* /var/log/hawkey.log*
# /run is a tmpfs at runtime. Remove temporary files left by package scripts.
rm -rf /run/dnf /run/openvpn-client /run/openvpn-server /run/selinux-policy
