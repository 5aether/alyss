#!/usr/bin/env bash
# Mandara Shell from the official, version-pinned GitHub release RPM.
# The RPM is verified against its published SHA-256 before installation.
# It ships mandara, mandara-agent, mandara-wallgen, mandara-boot-look,
# the desktop entry, icons, PAM file, licenses and language packs.
set -euo pipefail

MANDARA_VERSION="0.65.0"

# SHA-256 sums from the release's SHA256SUMS asset.
declare -A MANDARA_SHA256=(
    [x86_64]="72ddfd5c67bce8261ac6dbe40f576245503577c042384b42752e8b789ca3998c"
    [aarch64]="1884b8c89348b343b32337471502e75523c1af91402c89b4d39bada5cab0b6cd"
)

rpm_arch="$(rpm --eval '%{_arch}')"
sha256="${MANDARA_SHA256[$rpm_arch]:?unsupported architecture: $rpm_arch}"

rpm_file="/tmp/mandara-${MANDARA_VERSION}-1.${rpm_arch}.rpm"
url="https://github.com/theHamdiz/mandara/releases/download/v${MANDARA_VERSION}/mandara-${MANDARA_VERSION}-1.${rpm_arch}.rpm"

curl --proto '=https' --tlsv1.2 -fsSL -o "${rpm_file}" "${url}"
printf '%s  %s\n' "${sha256}" "${rpm_file}" | sha256sum -c -

# dnf resolves the RPM runtime dependencies (libwayland-client, libxkbcommon,
# vulkan-loader, fontconfig, freetype, pam).
dnf5 install -y --setopt=install_weak_deps=False "${rpm_file}"
rm -f "${rpm_file}"
