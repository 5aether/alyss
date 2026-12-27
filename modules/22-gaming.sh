#!/usr/bin/env bash
# Gaming base for both images: native Steam, GameMode, MangoHud and Gamescope,
# GPU firmware and CPU microcode. RPM Fusion is enabled in module 12.
set -euo pipefail

# Steam is native, not Flatpak: the No Hesi and Content Manager commands use
# the Steam library and Proton. ntsync-autoload loads the NTSYNC module at
# boot, which helps Wine and Proton sync.
# Do not install weak dependencies: Steam recommends the GNOME Shell appindicator
# extension, which would pull GNOME Shell and GDM into the image.
dnf5 install -y --setopt=install_weak_deps=False \
    steam steam-devices gamemode gamemode.i686 gamescope mangohud mangohud.i686 \
    protontricks winetricks \
    ntsync-autoload \
    amd-gpu-firmware intel-gpu-firmware amd-ucode-firmware microcode_ctl

for tool in steam gamemoded gamemoderun mangohud gamescope protontricks winetricks; do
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
