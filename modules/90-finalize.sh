#!/usr/bin/env bash
# Remove build-only package repositories, caches and logs so they do not stay
# in the image.
set -euo pipefail

# Skwir, RPM Fusion and the Universal Blue Copr are only needed while building
# the image. Updates come from the image itself.
find /etc/yum.repos.d -maxdepth 1 -type f \
    \( -iname '*rpmfusion*' -o -iname '*skwir*' -o -iname '*ublue*' -o -iname '*copr*' \
       -o -iname '*negativo*' -o -iname '*nvidia*' \) \
    -delete
find /etc/pki/rpm-gpg -maxdepth 1 -type f \
    \( -iname '*rpmfusion*' -o -iname '*skwir*' -o -iname '*ublue*' -o -iname '*copr*' \
       -o -iname '*negativo*' -o -iname '*nvidia*' \) \
    -delete

rm -rf /var/cache/dnf /var/cache/libdnf5 /var/lib/dnf /var/lib/dnf5
rm -rf /var/log/dnf5.log* /var/log/hawkey.log*
# /run is a tmpfs at runtime. Remove temporary files left by package scripts.
rm -rf /run/dnf /run/openvpn-client /run/openvpn-server /run/selinux-policy
rm -rf /var/tmp/* /tmp/*
