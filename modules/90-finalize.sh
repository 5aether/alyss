#!/usr/bin/env bash
# Remove package repositories, package manager state, caches, logs, docs and
# build-only files so the final image is small and immutable.
set -euo pipefail

# xdg-user-dirs was only needed during the build to create the default user
# folders in /etc/skel. Remove the package so its command, autostart entry,
# service and translations are not shipped.
dnf5 remove -y --no-autoremove xdg-user-dirs
if rpm -q xdg-user-dirs >/dev/null 2>&1; then
    echo "ERROR: the xdg-user-dirs package is still installed" >&2
    exit 1
fi

# No package repositories in the final image. Updates come from the bootc
# image. Module 12 and module 16 use repositories only during the build.
for dir in /etc/yum.repos.d /usr/share/dnf5/repos.d; do
    if [[ -d ${dir} ]]; then
        find -L "${dir}" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
    fi
done
rm -rf /etc/dnf/repos.override.d

# Remove RPM Fusion and build-only repository signing keys.
for dir in /etc/pki/rpm-gpg /usr/share/pki/rpm-gpg; do
    if [[ -d ${dir} ]]; then
        find "${dir}" -maxdepth 1 -type f \
            \( -iname '*skwir*' -o -iname '*ublue*' -o -iname '*copr*' \
               -o -iname '*negativo*' -o -iname '*nvidia*' \
               -o -iname '*rpmfusion*' \) \
            -delete
    fi
done

# Fail the build if any repository file remains in the final image.
for dir in /etc/yum.repos.d /usr/share/dnf5/repos.d; do
    if compgen -G "${dir}/*" >/dev/null; then
        echo "ERROR: repository files remain in ${dir}" >&2
        exit 1
    fi
done

# Remove documentation, translations, locale sources and other build-only data.
rm -rf /usr/share/doc /usr/share/man /usr/share/info /usr/share/gtk-doc \
    /usr/share/help /usr/share/ri /usr/share/devhelp \
    /usr/share/git-gui /usr/share/gitk \
    /usr/share/i18n/locales /usr/share/i18n/charmaps \
    /usr/share/test /usr/share/tests /usr/share/debug \
    /usr/lib/debug /usr/src
find /usr/share/locale -mindepth 1 -maxdepth 1 ! -name 'en*' \
    ! -name 'locale.alias' -exec rm -rf {} + 2>/dev/null || true

# The shell and user session use en_US.UTF-8. Fail if its compiled locale is
# missing so the image cannot boot into locale warnings.
if [[ ! -d /usr/lib/locale/en_US.utf8 ]]; then
    echo "ERROR: en_US.UTF-8 locale is missing" >&2
    exit 1
fi

# Remove Python bytecode caches. Keep bytecode that has no .py source:
# Fedora ships some encodings (for example cp437) as .pyc files only, and
# zipfile needs cp437 to read ZIP files. Deleting those breaks Python.
while IFS= read -r -d '' f; do
    case "$f" in
        */__pycache__/*)
            base=${f##*/}
            mod=${base%%.*}
            parent=${f%/__pycache__/*}
            [[ -f "$parent/$mod.py" ]] || continue
            ;;
        *)
            [[ -f "${f%.*}.py" ]] || continue
            ;;
    esac
    rm -f "$f"
    continue
done < <(find /usr/lib /usr/lib64 /usr/share -type f \
    \( -name '*.pyc' -o -name '*.pyo' \) -print0 2>/dev/null)
find /usr/lib /usr/lib64 /usr/share -type d -name __pycache__ \
    -empty -delete 2>/dev/null || true

# Fail the build if Python lost its legacy encodings (zipfile needs cp437).
if ! python3 -c 'import encodings.cp437, encodings.cp1252' >/dev/null 2>&1; then
    echo "ERROR: Python legacy encodings are missing" >&2
    exit 1
fi

# Remove package manager caches and logs.
rm -rf /var/cache/dnf /var/cache/libdnf5 /var/cache/man \
    /var/cache/fontconfig /var/cache/ldconfig /var/lib/dnf /var/lib/dnf5
rm -rf /var/log/dnf5.log* /var/log/hawkey.log*
# xkbcomp leaves a regular file in /var. bootc lint expects only directories
# and symlinks in /var; /var/lib/xkb is covered by tmpfiles.d.
rm -f /var/lib/xkb/README.compiled
# /run is a tmpfs at runtime. Remove temporary files left by package scripts.
find /run -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true
rm -rf /var/tmp/* /tmp/*
# /boot is machine-local state. The kernel lives in /usr/lib/modules.
if [[ -d /boot ]]; then
    find /boot -mindepth 1 -delete
fi
install -d -m 0755 /boot
