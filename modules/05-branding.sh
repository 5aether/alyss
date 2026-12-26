#!/usr/bin/env bash
# Alyss branding. The version is read from the Fedora base image, so changing
# the FROM tag (for example 45 -> 46) updates every branded file automatically.
set -euo pipefail

# Read the version and lifecycle data from the unmodified Fedora os-release.
# shellcheck source=/dev/null
. /usr/lib/os-release
ALYSS_VERSION="${VERSION_ID:?Fedora base os-release has no VERSION_ID}"
BASE_RELEASE_TYPE="${RELEASE_TYPE:-stable}"
BASE_SUPPORT_END="${SUPPORT_END:-}"

tmp="$(mktemp)"
cat > "${tmp}" <<EOF
NAME="Alyss"
VERSION="${ALYSS_VERSION}"
ID=alyss
ID_LIKE="fedora"
VERSION_ID="${ALYSS_VERSION}"
VERSION_CODENAME=""
PRETTY_NAME="Alyss ${ALYSS_VERSION}"
ANSI_COLOR="0;38;2;110;170;255"
CPE_NAME="cpe:/o:alyss:alyss:${ALYSS_VERSION}"
DEFAULT_HOSTNAME="alyss"
HOME_URL="https://github.com/5aether/alyss"
DOCUMENTATION_URL="https://github.com/5aether/alyss#readme"
SUPPORT_URL="https://github.com/5aether/alyss/issues"
BUG_REPORT_URL="https://github.com/5aether/alyss/issues"
RELEASE_TYPE="${BASE_RELEASE_TYPE}"
VARIANT="Alyss"
VARIANT_ID=alyss
IMAGE_ID=alyss
IMAGE_VERSION="${ALYSS_VERSION}"
EOF
if [ -n "${BASE_SUPPORT_END}" ]; then
    printf 'SUPPORT_END=%s\n' "${BASE_SUPPORT_END}" >> "${tmp}"
fi
install -m 0644 "${tmp}" /usr/lib/os-release
rm -f "${tmp}"

# sys-release files (used by installers, bootupd and console tools).
printf 'Alyss release %s\n' "${ALYSS_VERSION}" > /usr/lib/fedora-release
printf 'Alyss release %s\n' "${ALYSS_VERSION}" > /usr/lib/alyss-release
ln -sfn ../usr/lib/alyss-release /etc/alyss-release
printf 'cpe:/o:alyss:alyss:%s\n' "${ALYSS_VERSION}" > /usr/lib/system-release-cpe
