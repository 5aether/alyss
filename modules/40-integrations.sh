#!/usr/bin/env bash
# System files, login manager, services and default user settings.
set -euo pipefail

# greetd is the login manager and Niri runs Mandara Login.
dnf5 install -y --setopt=install_weak_deps=False greetd cage

# Bazaar (a Flatpak app) is the only app store. Remove other app store programs
# in case the base image or a dependency installs one.
mapfile -t other_stores < <(
    rpm -qa --qf '%{NAME}\n' |
        grep -E '^(gnome-software|gnome-packagekit|plasma-discover(-.*)?|dnfdragora|apper|pamac)$' |
        sort -u || true
)
if (( ${#other_stores[@]} > 0 )); then
    dnf5 remove -y --no-autoremove "${other_stores[@]}"
fi
mapfile -t remaining_stores < <(
    rpm -qa --qf '%{NAME}\n' |
        grep -E '^(gnome-software|gnome-packagekit|plasma-discover(-.*)?|dnfdragora|apper|pamac)$' ||
        true
)
if (( ${#remaining_stores[@]} > 0 )); then
    echo "ERROR: app stores other than Bazaar are installed: ${remaining_stores[*]}" >&2
    exit 1
fi

# Copy configuration files and overrides from files/ into the image.
cp -af /ctx/files/. /

# Compile gsettings schemas after copying the Alyss GTK defaults.
if [[ -f /usr/share/glib-2.0/schemas/99_alyss-gtk.gschema.override ]]; then
    glib-compile-schemas /usr/share/glib-2.0/schemas
fi

# Media folders used by Mandara Login.
install -d -m 0755 \
    /usr/share/mandara/login/videos \
    /usr/share/mandara/login/backgrounds

# Create Mandara's default config and Niri drop-in for new users in /etc/skel.
# Mandara's own setup tool writes them, so they match the installed version.
HOME=/etc/skel \
XDG_CONFIG_HOME=/etc/skel/.config \
XDG_DATA_HOME=/etc/skel/.local/share \
    mandara setup --compositor niri --autostart

# Keep Mandara's GTK and kitty integrations on for new users, so its palette is
# written into ~/.config/gtk-3.0, ~/.config/gtk-4.0 (and picked up by Flatpaks)
# and ~/.config/kitty/themes/mandara.conf, which kitty includes.
mandara_config="/etc/skel/.config/mandara/config.toml"
if [[ -f "${mandara_config}" ]]; then
    python3 - "${mandara_config}" <<'PY'
import re
import sys

KEYS = ('gtk4', 'kitty')

path = sys.argv[1]
text = open(path).read()
lines = text.splitlines(keepends=True)
out = []
in_integrations = False
has_integrations = False
seen = set()
key_re = re.compile(r'^\s*(gtk4|kitty)\s*=')
for line in lines:
    stripped = line.strip()
    section = re.match(r'^\[([^\]]+)\]', stripped)
    if section:
        in_integrations = (section.group(1).strip() == 'integrations')
        has_integrations = has_integrations or in_integrations
        out.append(line)
        continue
    match = key_re.match(line) if in_integrations else None
    if match:
        key = match.group(1)
        if key not in seen:
            out.append(f'{key} = true\n')
            seen.add(key)
    else:
        out.append(line)
missing = [key for key in KEYS if key not in seen]
if missing:
    if has_integrations:
        for index, line in enumerate(out):
            if line.strip() == '[integrations]':
                insert_at = index + 1
                break
        out[insert_at:insert_at] = [f'{key} = true\n' for key in missing]
    else:
        if out and not out[-1].endswith('\n'):
            out[-1] += '\n'
        if out and out[-1].strip():
            out.append('\n')
        out.append('[integrations]\n')
        out.extend(f'{key} = true\n' for key in missing)
open(path, 'w').write(''.join(out))
PY
    if ! grep -Eq '^gtk4 = true$' "${mandara_config}" ||
        ! grep -Eq '^kitty = true$' "${mandara_config}"; then
        echo "ERROR: Mandara gtk4 and kitty integrations are not enabled" >&2
        exit 1
    fi
fi

# Create the default user folders (Desktop, Documents, Downloads, ...) and
# /etc/skel/.config/user-dirs.dirs for new users. The xdg-user-dirs package is
# only needed during the build; module 90 removes it.
LANG=en_US.UTF-8 HOME=/etc/skel XDG_CONFIG_HOME=/etc/skel/.config \
    xdg-user-dirs-update

# Remove setup files that new users should not get.
rm -rf /etc/skel/.cache /etc/skel/.local/state \
    /etc/skel/.local/share/mandara/doctor-backups

# greetd starts Mandara Login. Niri is the Wayland session.
systemctl enable greetd.service
systemctl set-default graphical.target

# The Handbrake joystick service is always on from boot. ujust setup-handbrake
# writes the device choice and the USB rule.
systemctl enable handbrake.service

# Install Bazaar, Flatseal and DistroShelf from Flathub on first boot. The
# helper keeps retrying until the network is online and respects a user who
# removes an app later. Fedora's Flatpak remote is not used. Flathub is set up
# by /usr/share/flatpak/remotes.d/flathub.flatpakrepo.
for file in \
    /usr/share/flatpak/preinstall.d/bazaar.preinstall \
    /usr/share/flatpak/preinstall.d/flatseal.preinstall \
    /usr/share/flatpak/preinstall.d/distroshelf.preinstall \
    /usr/share/flatpak/preinstall.d/adw-gtk3.preinstall \
    /usr/share/flatpak/preinstall.d/adw-gtk3-dark.preinstall; do
    if [[ ! -f "${file}" ]]; then
        echo "ERROR: missing Flatpak preinstall file: ${file}" >&2
        exit 1
    fi
done
if [[ ! -x /usr/libexec/alyss/flatpak-preinstall ]]; then
    echo "ERROR: missing executable Flatpak preinstall helper" >&2
    exit 1
fi
systemctl enable flatpak-preinstall.service
systemctl disable flatpak-add-fedora-repos.service
systemctl mask flatpak-add-fedora-repos.service

# The Alyss Updater GUI binary is published by the alyss-updater repository
# and installed by the Containerfile. Only the binary ships in the final image.
if [[ ! -x /usr/bin/alyss-updater ]]; then
    echo "ERROR: /usr/bin/alyss-updater is missing or not executable" >&2
    exit 1
fi
if [[ ! -f /usr/bin/alyss-update ]]; then
    echo "ERROR: /usr/bin/alyss-update is missing" >&2
    exit 1
fi
if [[ ! -f /usr/share/applications/alyss-updater.desktop ]]; then
    echo "ERROR: missing Alyss Updater desktop file" >&2
    exit 1
fi

# The Alyss Utilities GUI binary is published by the alyss-utilities repository
# and installed by the Containerfile.
if [[ ! -x /usr/bin/alyss-utilities ]]; then
    echo "ERROR: /usr/bin/alyss-utilities is missing or not executable" >&2
    exit 1
fi
if [[ ! -f /usr/share/applications/alyss-utilities.desktop ]]; then
    echo "ERROR: missing Alyss Utilities desktop file" >&2
    exit 1
fi

# The shell theme service writes ~/.config/zsh/mandara.zsh and
# ~/.config/starship.toml from the Mandara colors at login and when the
# generated GTK or kitty theme files change.
for file in \
    /usr/lib/systemd/user/alyss-shell-theme.service \
    /usr/lib/systemd/user/alyss-shell-theme.path; do
    if [[ ! -f "${file}" ]]; then
        echo "ERROR: missing shell theme unit: ${file}" >&2
        exit 1
    fi
done
if [[ ! -x /usr/libexec/alyss/shell-theme ]]; then
    echo "ERROR: /usr/libexec/alyss/shell-theme is missing or not executable" >&2
    exit 1
fi
install -d -m 0755 \
    /etc/systemd/user/default.target.wants \
    /etc/systemd/user/paths.target.wants
ln -sfn /usr/lib/systemd/user/alyss-shell-theme.service \
    /etc/systemd/user/default.target.wants/alyss-shell-theme.service
ln -sfn /usr/lib/systemd/user/alyss-shell-theme.path \
    /etc/systemd/user/paths.target.wants/alyss-shell-theme.path

# The automatic update check runs for every user and notifies the user when
# a new Alyss release exists. The settings in Alyss Updater enable or disable
# this user timer.
for file in \
    /usr/lib/systemd/user/alyss-update-check.service \
    /usr/lib/systemd/user/alyss-update-check.timer; do
    if [[ ! -f "${file}" ]]; then
        echo "ERROR: missing update check file: ${file}" >&2
        exit 1
    fi
done
install -d -m 0755 /etc/systemd/user/timers.target.wants
ln -sfn /usr/lib/systemd/user/alyss-update-check.timer \
    /etc/systemd/user/timers.target.wants/alyss-update-check.timer

# New images are built every day at 10:00 UTC. Automatic bootc updates are
# disabled by default; Alyss Updater can enable them in its settings.
for unit in bootc-fetch-apply-updates.timer bootc-fetch-apply-updates.service; do
    if [[ -e "/usr/lib/systemd/system/${unit}" || -e "/etc/systemd/system/${unit}" ]]; then
        systemctl mask "${unit}"
    fi
done
