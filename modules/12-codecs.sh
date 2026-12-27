#!/usr/bin/env bash
# Enable RPM Fusion for the final image, replace Fedora's restricted codec
# packages with the full RPM Fusion builds, and install the nonfree codecs.
set -euo pipefail

# shellcheck source=/dev/null
. /usr/lib/os-release
FEDORA_VERSION="${VERSION_ID:?os-release has no VERSION_ID}"

# RPM Fusion stays in the final image. Module 90 keeps its repository files
# and signing keys and fails the build if they are missing.
dnf5 install -y --setopt=install_weak_deps=False \
    dnf5-plugins \
    "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_VERSION}.noarch.rpm" \
    "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${FEDORA_VERSION}.noarch.rpm"

# libdvdcss for DVD playback is in the RPM Fusion Free tainted repository.
dnf5 install -y --setopt=install_weak_deps=False rpmfusion-free-release-tainted

# The OpenH264 GStreamer plugin comes from the Cisco repository when Fedora
# ships that repository. Enable it if it exists and is disabled.
for repo in /usr/share/dnf5/repos.d/fedora-cisco-openh264.repo \
    /etc/yum.repos.d/fedora-cisco-openh264.repo; do
    if [[ -f ${repo} ]]; then
        dnf5 config-manager setopt fedora-cisco-openh264.enabled=1
        break
    fi
done

# The full ffmpeg build replaces the Fedora -free libraries in one
# transaction. --allowerasing lets dnf remove the conflicting free libraries.
if rpm -q ffmpeg-free >/dev/null 2>&1; then
    dnf5 swap -y ffmpeg-free ffmpeg --allowerasing
else
    dnf5 install -y --allowerasing ffmpeg
fi

# fdk-aac provides the full AAC encoder and the same library soname as
# fdk-aac-free.
if rpm -q fdk-aac-free >/dev/null 2>&1; then
    dnf5 swap -y fdk-aac-free fdk-aac --allowerasing
else
    dnf5 install -y fdk-aac
fi

# Mesa's VA-API and Vulkan drivers with the codecs. Swap Fedora's drivers when
# they are installed; the freeworld packages provide the same driver names.
if rpm -q mesa-va-drivers >/dev/null 2>&1; then
    dnf5 swap -y mesa-va-drivers mesa-va-drivers-freeworld --allowerasing
else
    dnf5 install -y mesa-va-drivers-freeworld
fi
if rpm -q mesa-vulkan-drivers >/dev/null 2>&1; then
    dnf5 swap -y mesa-vulkan-drivers mesa-vulkan-drivers-freeworld --allowerasing
else
    dnf5 install -y mesa-vulkan-drivers-freeworld
fi

# Full GStreamer plugins and the remaining codecs. gstreamer1-plugins-ugly
# and gstreamer1-plugins-bad-freeworld add to the Fedora plugins; they do not
# replace gstreamer1-plugins-ugly-free or gstreamer1-plugins-bad-free.
dnf5 install -y --setopt=install_weak_deps=False \
    gstreamer1-plugins-bad-freeworld \
    gstreamer1-plugins-ugly \
    gstreamer1-plugins-good \
    gstreamer1-plugins-good-extras \
    gstreamer1-plugins-bad-free \
    gstreamer1-plugins-bad-free-extras \
    gstreamer1-plugin-openh264 \
    gstreamer1-plugin-dav1d \
    gstreamer1-vaapi \
    gstreamer1-svt-vp9 \
    libheif-freeworld \
    intel-media-driver \
    pipewire-codec-aptx \
    libdvdcss

# Remove any restricted package that survived the swap.
mapfile -t free_left < <(
    rpm -qa --qf '%{NAME}\n' |
        grep -Ex '^(ffmpeg-free|libavcodec-free|libavdevice-free|libavfilter-free|libavformat-free|libavutil-free|libpostproc-free|libswresample-free|libswscale-free|fdk-aac-free)$' |
        sort -u || true
)
if (( ${#free_left[@]} > 0 )); then
    dnf5 remove -y "${free_left[@]}"
fi

# The build fails if a codec package is missing or a free package remains.
for pkg in ffmpeg ffmpeg-libs gstreamer1-plugins-bad-freeworld \
    gstreamer1-plugins-ugly gstreamer1-plugins-bad-free-extras \
    gstreamer1-plugins-good-extras gstreamer1-plugin-openh264 \
    gstreamer1-plugin-dav1d gstreamer1-vaapi gstreamer1-svt-vp9 fdk-aac \
    libheif-freeworld mesa-va-drivers-freeworld mesa-vulkan-drivers-freeworld \
    intel-media-driver libdvdcss; do
    if ! rpm -q "${pkg}" >/dev/null 2>&1; then
        echo "ERROR: codec package is missing: ${pkg}" >&2
        exit 1
    fi
done
for pkg in ffmpeg-free libavcodec-free libavdevice-free libavfilter-free \
    libavformat-free libavutil-free libpostproc-free libswresample-free \
    libswscale-free fdk-aac-free; do
    if rpm -q "${pkg}" >/dev/null 2>&1; then
        echo "ERROR: free codec package is installed: ${pkg}" >&2
        exit 1
    fi
done
if ! ffmpeg -hide_banner -encoders 2>/dev/null | grep 'libx264' >/dev/null; then
    echo "ERROR: ffmpeg has no libx264 encoder" >&2
    exit 1
fi
if ! ffmpeg -hide_banner -encoders 2>/dev/null | grep 'libx265' >/dev/null; then
    echo "ERROR: ffmpeg has no libx265 encoder" >&2
    exit 1
fi
