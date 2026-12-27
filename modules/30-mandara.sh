#!/usr/bin/env bash
# Install the latest Mandara Shell release RPM for this architecture.
# Every build checks GitHub for the newest release and verifies the RPM
# against the published SHA256SUMS file before installing it. The RPM includes
# mandara, mandara-agent, mandara-wallgen, mandara-boot-look, the desktop
# entry, icons, PAM file, licenses and language packs.
set -euo pipefail

rpm_arch="$(rpm --eval '%{_arch}')"

# The releases/latest URL redirects to /releases/tag/vX.Y.Z. This avoids the
# GitHub API rate limit and skips pre-releases.
release_url="$(curl --proto '=https' --tlsv1.2 -fsSLI -o /dev/null \
    -w '%{url_effective}' https://github.com/theHamdiz/mandara/releases/latest)"
tag="${release_url##*/}"
if [[ ! ${tag} =~ ^v[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z]+)*$ ]]; then
    echo "ERROR: could not find the latest Mandara release tag (got '${tag}')" >&2
    exit 1
fi
version="${tag#v}"
rpm_name="mandara-${version}-1.${rpm_arch}.rpm"
base_url="https://github.com/theHamdiz/mandara/releases/download/${tag}"

rpm_file="/tmp/${rpm_name}"
sha_file="/tmp/mandara-SHA256SUMS"
trap 'rm -f "${rpm_file}" "${sha_file}"' EXIT

curl --proto '=https' --tlsv1.2 -fsSL -o "${sha_file}" "${base_url}/SHA256SUMS"
sha256="$(awk -v name="${rpm_name}" '$2 == name { print $1 }' "${sha_file}")"
if [[ ! ${sha256} =~ ^[0-9a-f]{64}$ ]]; then
    echo "ERROR: no SHA-256 sum for ${rpm_name} in the ${tag} release" >&2
    exit 1
fi

echo "Installing Mandara ${tag} (${rpm_arch})"
curl --proto '=https' --tlsv1.2 -fsSL -o "${rpm_file}" "${base_url}/${rpm_name}"
printf '%s  %s\n' "${sha256}" "${rpm_file}" | sha256sum -c -

# dnf installs the runtime libraries the RPM needs, such as libwayland-client,
# libxkbcommon, vulkan-loader, fontconfig, freetype and pam.
dnf5 install -y --setopt=install_weak_deps=False "${rpm_file}"

installed_version="$(rpm -q --qf '%{VERSION}' mandara)"
if [[ "${installed_version}" != "${version}" ]]; then
    echo "ERROR: installed Mandara ${installed_version}, expected ${version}" >&2
    exit 1
fi
