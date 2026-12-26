#!/usr/bin/env bash
# Install Skwir from its Fedora repository and make it the only file manager.
set -euo pipefail

# Install Skwir's repository package, then install Skwir from that repository.
dnf5 install -y https://skwir.org/rpm/fedora/own/skwir-repository.rpm
dnf5 install -y skwir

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
