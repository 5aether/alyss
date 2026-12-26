#!/usr/bin/env bash
# Gaming base for both images: native Steam, GameMode, MangoHud and Gamescope,
# hardware video decode for AMD and Intel, GPU firmware and CPU microcode.
# RPM Fusion is used only during the build; module 90 removes its repo files.
set -euo pipefail

# shellcheck source=/dev/null
. /usr/lib/os-release
FEDORA_VERSION="${VERSION_ID:?os-release has no VERSION_ID}"

dnf5 install -y --setopt=install_weak_deps=False \
    "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_VERSION}.noarch.rpm" \
    "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${FEDORA_VERSION}.noarch.rpm"

# Steam is native, not Flatpak: the No Hesi and Content Manager commands use
# the Steam library and Proton. Mesa freeworld adds the H.264 and H.265
# hardware video decode that Fedora's Mesa leaves out. ntsync-autoload loads
# the NTSYNC module at boot, which helps Wine and Proton sync.
dnf5 install -y \
    steam steam-devices gamemode gamemode.i686 gamescope mangohud mangohud.i686 \
    mesa-va-drivers-freeworld intel-media-driver ntsync-autoload \
    amd-gpu-firmware intel-gpu-firmware amd-ucode-firmware intel-ucode-firmware

for tool in steam gamemoded gamemoderun mangohud gamescope; do
    if ! command -v "${tool}" >/dev/null; then
        echo "ERROR: the gaming package did not install ${tool}" >&2
        exit 1
    fi
done

if [[ ! -f /usr/lib/systemd/user/gamemoded.service ]]; then
    echo "ERROR: gamemoded.service is missing from the gamemode package" >&2
    exit 1
fi

# GameMode runs as a user service. Enable it for every user.
systemctl --global enable gamemoded.service
