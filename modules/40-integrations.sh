#!/usr/bin/env bash
# System files, login manager, services and per-user defaults.
set -euo pipefail

# greetd is the login manager; cage is the kiosk compositor for Mandara Login.
dnf5 install -y --setopt=install_weak_deps=False greetd cage

# Install declarative configuration and overrides from files/.
cp -af /ctx/files/. /

# Media folders read by Mandara Login.
install -d -m 0755 \
    /usr/share/mandara/login/videos \
    /usr/share/mandara/login/backgrounds

# Seed Mandara's default config and Niri drop-in for new users (from /etc/skel),
# using Mandara's own setup tool so the generated files match the installed version.
HOME=/etc/skel \
XDG_CONFIG_HOME=/etc/skel/.config \
XDG_DATA_HOME=/etc/skel/.local/share \
    mandara setup --compositor niri --autostart

# Remove setup artifacts that are not user defaults.
rm -rf /etc/skel/.cache /etc/skel/.local/state \
    /etc/skel/.local/share/mandara/doctor-backups

# greetd starts Mandara Login; Niri is offered as the session.
systemctl enable greetd.service
systemctl set-default graphical.target
