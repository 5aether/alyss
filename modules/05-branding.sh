#!/usr/bin/env bash
# Set up Alyss branding. The version is Fedora major.build, for example
# 45.123. The build workflow sets ALYSS_VERSION; local builds fall back to the
# Fedora base VERSION_ID, so a new FROM tag (for example 45 -> 46) updates the
# major number.
set -euo pipefail

# Read the version and lifecycle data from the original Fedora os-release.
# shellcheck source=/dev/null
. /usr/lib/os-release
BASE_VERSION="${VERSION_ID:?Fedora base os-release has no VERSION_ID}"
ALYSS_VERSION="${ALYSS_VERSION:-${BASE_VERSION}}"
if [[ ! ${ALYSS_VERSION} =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
    echo "ERROR: invalid Alyss version: ${ALYSS_VERSION}" >&2
    exit 1
fi
BASE_RELEASE_TYPE="${RELEASE_TYPE:-stable}"
BASE_SUPPORT_END="${SUPPORT_END:-}"

tmp="$(mktemp)"
cat > "${tmp}" <<EOF
NAME="Alyss"
VERSION="${ALYSS_VERSION}"
ID=alyss
ID_LIKE="fedora"
# Keep VERSION_ID at the Fedora major (for example 45) so Fedora tools,
# dnf $releasever and RPM Fusion URLs keep working. The full Alyss version
# (for example 45.34) is in ALYSS_VERSION and IMAGE_VERSION.
VERSION_ID="${BASE_VERSION}"
ALYSS_VERSION="${ALYSS_VERSION}"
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
LOGO=alyss-linux
EOF
if [ -n "${BASE_SUPPORT_END}" ]; then
    printf 'SUPPORT_END=%s\n' "${BASE_SUPPORT_END}" >> "${tmp}"
fi
install -m 0644 "${tmp}" /usr/lib/os-release
rm -f "${tmp}"

# Release files used by installers, bootupd and console tools.
printf 'Alyss release %s\n' "${ALYSS_VERSION}" > /usr/lib/fedora-release
printf 'Alyss release %s\n' "${ALYSS_VERSION}" > /usr/lib/alyss-release
ln -sfn ../usr/lib/alyss-release /etc/alyss-release
printf 'cpe:/o:alyss:alyss:%s\n' "${ALYSS_VERSION}" > /usr/lib/system-release-cpe
