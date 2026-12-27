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

# New Steam clients store app info in appcache/appinfo/appinfo_XX.vdf shards
# instead of appcache/appinfo.vdf. Fedora 45 still ships protontricks 1.14.1,
# which crashes with FileNotFoundError for appinfo.vdf. Put the protontricks
# 1.15.2 Python files over the packaged ones until Fedora ships this version.
pt_version=1.15.2
pt_sha256=76f922798dc6876b6fb825d15fa4c99d00ec120af8ccdc2afd887c77c9db8c16
pt_tar="/tmp/protontricks-${pt_version}.tar.gz"
pt_dir="/tmp/protontricks-${pt_version}"
trap 'rm -rf "${pt_tar}" "${pt_dir}"' EXIT
curl --proto '=https' --tlsv1.2 -fsSL -o "${pt_tar}" \
    "https://files.pythonhosted.org/packages/source/p/protontricks/protontricks-${pt_version}.tar.gz"
printf '%s  %s\n' "${pt_sha256}" "${pt_tar}" | sha256sum -c -
tar -xzf "${pt_tar}" -C /tmp
site_dir="$(python3 -c 'import os, protontricks; print(os.path.dirname(protontricks.__file__))')"
cp -a "${pt_dir}/src/protontricks/." "${site_dir}/"
# The sdist files are owned by an unknown user and have no world read or
# execute permission (750/640). Make them readable for every user.
chown -R root:root "${site_dir}"
chmod -R u=rwX,go=rX "${site_dir}"
find "${site_dir}" -name '__pycache__' -type d -prune -exec rm -rf {} +
installed_pt="$(python3 -c 'import protontricks; print(protontricks.__version__)')"
# Check the import as an unprivileged user, since root reads any file.
setpriv --reuid=1000 --regid=1000 --clear-groups python3 -c 'import protontricks.cli.main' || {
    echo "ERROR: protontricks is not readable for a normal user" >&2
    exit 1
}
if [[ "${installed_pt}" != "${pt_version}" ]]; then
    echo "ERROR: installed protontricks ${installed_pt}, expected ${pt_version}" >&2
    exit 1
fi
grep -q '_iter_v42_appinfo_dir' "${site_dir}/steam.py" || {
    echo "ERROR: protontricks cannot read the sharded appinfo cache" >&2
    exit 1
}
# Steam can store the folder name of a custom Proton in CompatToolMapping
# (GE-Proton11-20) instead of the internal name in compatibilitytool.vdf
# (GE-Proton11-20-x86_64). Let Protontricks find the tool by its folder too.
python3 - "${site_dir}/steam.py" <<'PY'
import sys

path = sys.argv[1]
text = open(path, encoding="utf-8").read()
old = '''        try:
            app = next(
                app for app in steam_apps if app.name == compat_tool_name
            )
            logger.info(
                "Found active custom compatibility tool: %s", app.name
            )
            return app
        except StopIteration:
            pass
'''
new = old + '''
        # Steam can store the folder name of a custom Proton in
        # CompatToolMapping (GE-Proton11-20) instead of the internal name from
        # compatibilitytool.vdf (GE-Proton11-20-x86_64).
        for app in steam_apps:
            if (
                app.appid is None
                and app.install_path is not None
                and app.install_path.name == compat_tool_name
                and (app.install_path / "compatibilitytool.vdf").is_file()
            ):
                logger.info(
                    "Found active custom compatibility tool by folder name: %s",
                    app.name,
                )
                return app
'''
marker = "Found active custom compatibility tool by folder name"
if marker not in text:
    if old not in text:
        sys.exit("ERROR: protontricks steam.py patch point not found")
    open(path, "w", encoding="utf-8").write(text.replace(old, new, 1))
PY
grep -q 'Found active custom compatibility tool by folder name' "${site_dir}/steam.py" || {
    echo "ERROR: the protontricks folder name patch is missing" >&2
    exit 1
}
rm -rf "${pt_tar}" "${pt_dir}"
trap - EXIT

if [[ ! -f /usr/lib/systemd/user/gamemoded.service ]]; then
    echo "ERROR: gamemoded.service is missing from the gamemode package" >&2
    exit 1
fi

# GameMode runs as a user service. Enable it for every user.
systemctl --global enable gamemoded.service
