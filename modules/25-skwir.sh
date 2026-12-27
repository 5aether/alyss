#!/usr/bin/env bash
# Install Skwir from its Fedora repository with all its optional helpers and
# make it the only file manager.
set -euo pipefail

# Install Skwir's repository package, then install skwir-full (Skwir plus its
# optional readers) together with the GVfs backends and remote tools Skwir uses
# for drives, SMB/NFS, phones, cameras, Apple devices, SSH and cloud remotes.
dnf5 install -y https://skwir.org/rpm/fedora/own/skwir-repository.rpm
dnf5 install -y \
    skwir-full \
    gvfs gvfs-client gvfs-fuse gvfs-smb gvfs-nfs gvfs-mtp gvfs-gphoto2 gvfs-afc \
    udisks2 fuse-sshfs rsync rclone fuse3 avahi wsdd

# Fail the build if a Skwir drive or network dependency is missing. Fedora 45
# does not ship gvfs-afp or gvfs-archive, so only available backends are used.
required_packages=(
    skwir skwir-full gvfs gvfs-client gvfs-fuse gvfs-smb gvfs-nfs gvfs-mtp
    gvfs-gphoto2 gvfs-afc udisks2 fuse-sshfs rsync rclone fuse3 avahi wsdd
)
for package in "${required_packages[@]}"; do
    if ! rpm -q "${package}" >/dev/null 2>&1; then
        echo "ERROR: missing package: ${package}" >&2
        exit 1
    fi
done

gvfs_files=$(rpm -ql gvfs gvfs-client gvfs-fuse gvfs-smb gvfs-nfs gvfs-mtp gvfs-gphoto2 gvfs-afc udisks2)
for helper in \
    gvfsd gvfsd-fuse gvfsd-smb gvfsd-nfs gvfsd-mtp gvfsd-gphoto2 gvfsd-afc \
    gvfsd-network gvfsd-dnssd gvfsd-sftp gvfsd-dav gvfsd-ftp gvfsd-computer \
    gvfsd-wsdd gvfs-udisks2-volume-monitor; do
    if ! grep -q "/${helper}$" <<<"${gvfs_files}"; then
        echo "ERROR: missing GVfs helper: ${helper}" >&2
        exit 1
    fi
done

for cmd in gio udisksctl lsblk smbclient mount.cifs; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        echo "ERROR: missing drive or network command: ${cmd}" >&2
        exit 1
    fi
done

# Nearby servers (a NAS, a Mac or a Windows PC) are discovered with Avahi.
if [[ -f /usr/lib/systemd/system/avahi-daemon.service ]]; then
    systemctl enable avahi-daemon.service
fi

for path in \
    /usr/bin/skwir \
    /usr/share/applications/org.skwir.skwir.desktop \
    /usr/share/xdg-desktop-portal/portals/skwir.portal; do
    if [[ ! -e "${path}" ]]; then
        echo "ERROR: Skwir file is missing: ${path}" >&2
        exit 1
    fi
done

# Remove other file managers if the base image or a dependency adds one.
mapfile -t other_file_managers < <(
    rpm -qa --qf '%{NAME}\n' |
        grep -E '^(nautilus|dolphin|nemo|thunar|pcmanfm|pcmanfm-qt|caja|krusader|doublecmd-gtk|doublecmd-qt|gnome-commander|spacefm|rox-filer)$' |
        sort -u || true
)
if (( ${#other_file_managers[@]} > 0 )); then
    dnf5 remove -y --no-autoremove "${other_file_managers[@]}"
fi

# The build fails if another file manager is still in the image.
mapfile -t remaining_file_managers < <(
    rpm -qa --qf '%{NAME}\n' |
        grep -E '^(nautilus|dolphin|nemo|thunar|pcmanfm|pcmanfm-qt|caja|krusader|doublecmd-gtk|doublecmd-qt|gnome-commander|spacefm|rox-filer)$' ||
        true
)
if (( ${#remaining_file_managers[@]} > 0 )); then
    echo "ERROR: other file managers are installed: ${remaining_file_managers[*]}" >&2
    exit 1
fi

# Also fail if another desktop entry says it is a file manager.
mapfile -t other_desktop_entries < <(
    find /usr/share/applications -maxdepth 1 -name '*.desktop' -print0 |
        xargs -0 grep -lE '^Categories=.*FileManager' 2>/dev/null |
        grep -v '/org\.skwir\.skwir\.desktop$' || true
)
if (( ${#other_desktop_entries[@]} > 0 )); then
    echo "ERROR: other file manager desktop entries are installed: ${other_desktop_entries[*]}" >&2
    exit 1
fi
