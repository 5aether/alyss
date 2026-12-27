#!/usr/bin/env bash
# Remove build-only repositories, caches, logs and temporary files so they do
# not stay in the image. RPM Fusion stays installed and enabled.
set -euo pipefail

# Keep the RPM Fusion repositories and keys: the image uses the full codecs and
# users can install RPM Fusion packages. Remove only the build-only
# repositories (Skwir, Universal Blue, Copr, negativo17) and NVIDIA's
# third-party repositories.
for dir in /etc/yum.repos.d /usr/share/dnf5/repos.d; do
    if [[ -d ${dir} ]]; then
        find "${dir}" -maxdepth 1 \( -type f -o -type l \) \
            \( -iname '*skwir*' -o -iname '*ublue*' -o -iname '*copr*' \
               -o -iname '*negativo*' -o -iname '*nvidia*' \) \
            -delete
    fi
done
for dir in /etc/pki/rpm-gpg /usr/share/pki/rpm-gpg; do
    if [[ -d ${dir} ]]; then
        find "${dir}" -maxdepth 1 -type f \
            \( -iname '*skwir*' -o -iname '*ublue*' -o -iname '*copr*' \
               -o -iname '*negativo*' -o -iname '*nvidia*' \) \
            -delete
    fi
done

# Clear repository overrides left by the NVIDIA install script, then enable
# RPM Fusion in the final image.
rm -rf /etc/dnf/repos.override.d
install -d -m 0755 /etc/dnf/repos.override.d
dnf5 config-manager setopt \
    rpmfusion-free.enabled=1 \
    rpmfusion-free-updates.enabled=1 \
    rpmfusion-nonfree.enabled=1 \
    rpmfusion-nonfree-updates.enabled=1 \
    rpmfusion-free-tainted.enabled=1
for repo in /usr/share/dnf5/repos.d/fedora-cisco-openh264.repo \
    /etc/yum.repos.d/fedora-cisco-openh264.repo; do
    if [[ -f ${repo} ]]; then
        dnf5 config-manager setopt fedora-cisco-openh264.enabled=1
        break
    fi
done
for repo in rpmfusion-free.repo rpmfusion-nonfree.repo rpmfusion-free-tainted.repo; do
    if [[ ! -f "/usr/share/dnf5/repos.d/${repo}" && ! -f "/etc/yum.repos.d/${repo}" ]]; then
        echo "ERROR: RPM Fusion repository is missing: ${repo}" >&2
        exit 1
    fi
done

rm -rf /var/cache/dnf /var/cache/libdnf5 /var/lib/dnf /var/lib/dnf5
rm -rf /var/log/dnf5.log* /var/log/hawkey.log*
# xkbcomp leaves a regular file in /var. bootc lint expects only directories
# and symlinks in /var; /var/lib/xkb is covered by tmpfiles.d.
rm -f /var/lib/xkb/README.compiled
# /run is a tmpfs at runtime. Remove temporary files left by package scripts.
find /run -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true
rm -rf /var/tmp/* /tmp/*
# /boot is machine-local state. The kernel lives in /usr/lib/modules.
if [[ -d /boot ]]; then
    find /boot -mindepth 1 -delete
fi
install -d -m 0755 /boot
