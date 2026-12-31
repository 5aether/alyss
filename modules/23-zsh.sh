#!/usr/bin/env bash
# Zsh as the user shell, with the command-line tools used by .zshrc.
# System scripts and package scriptlets keep bash; the user gets zsh.
set -euo pipefail

dnf5 install -y --setopt=install_weak_deps=False \
    zsh fzf zoxide eza bat ripgrep fd-find btop

required_packages=(zsh fzf zoxide eza bat ripgrep fd-find btop)
for package in "${required_packages[@]}"; do
    if ! rpm -q "${package}" >/dev/null 2>&1; then
        echo "ERROR: missing package: ${package}" >&2
        exit 1
    fi
done
for cmd in zsh fzf zoxide eza bat rg fd btop; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        echo "ERROR: missing command: ${cmd}" >&2
        exit 1
    fi
done

# zsh is a valid login shell for chsh and usermod.
if ! grep -qx '/usr/bin/zsh' /etc/shells; then
    printf '/usr/bin/zsh\n' >> /etc/shells
fi

# New users get zsh as their login shell.
if [[ -f /etc/default/useradd ]] && grep -q '^SHELL=' /etc/default/useradd; then
    sed -i 's|^SHELL=.*|SHELL=/usr/bin/zsh|' /etc/default/useradd
else
    mkdir -p /etc/default
    printf 'SHELL=/usr/bin/zsh\n' >> /etc/default/useradd
fi
if ! grep -qx 'SHELL=/usr/bin/zsh' /etc/default/useradd; then
    echo "ERROR: /etc/default/useradd does not set zsh as the default shell" >&2
    exit 1
fi

# The shell configuration lives in the image (/etc/zshenv, /etc/zshrc and
# /usr/share/alyss/zsh). bash stays installed for system scripts, but new users
# get no shell startup files in /etc/skel.
rm -f /etc/skel/.bashrc /etc/skel/.bash_profile /etc/skel/.bash_logout \
    /etc/skel/.zshrc /etc/skel/.zprofile
