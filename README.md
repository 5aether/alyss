<p align="center">
  <img src="src/branding/AlyssLinux.png" width="620" alt="Alyss Linux">
</p>

<h1 align="center">Alyss</h1>

<p align="center">
  A focused Fedora bootc image built on <b>Niri</b>, <b>Mandara Shell</b> and <b>Wayland</b>.<br>
  Fast, purple, gaming-ready, and made to update as one clean image.
</p>

<p align="center">
  <a href="https://github.com/5aether/alyss/stargazers"><img src="https://img.shields.io/github/stars/5aether/alyss?style=for-the-badge&logo=github&color=8b5cf6&labelColor=1e1b4b&label=stars" alt="Stars"></a>
  <a href="https://github.com/5aether/alyss/network/members"><img src="https://img.shields.io/github/forks/5aether/alyss?style=for-the-badge&color=7c3aed&labelColor=1e1b4b&label=forks" alt="Forks"></a>
  <img src="https://img.shields.io/github/commit-activity/t/5aether/alyss?style=for-the-badge&color=a855f7&labelColor=1e1b4b&label=commits" alt="Commits">
  <a href="https://github.com/5aether/alyss/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/5aether/alyss/build.yml?style=for-the-badge&color=c084fc&labelColor=1e1b4b&label=image%20build" alt="Image build"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/5aether/alyss?style=for-the-badge&color=d946ef&labelColor=1e1b4b&label=license" alt="License"></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Fedora-45-8b5cf6?style=for-the-badge&labelColor=1e1b4b" alt="Fedora 45">
  <img src="https://img.shields.io/badge/base-bootc-7c3aed?style=for-the-badge&labelColor=1e1b4b" alt="bootc">
  <img src="https://img.shields.io/badge/Wayland-Niri-a855f7?style=for-the-badge&labelColor=1e1b4b" alt="Niri">
  <img src="https://img.shields.io/badge/shell-Mandara-c084fc?style=for-the-badge&labelColor=1e1b4b" alt="Mandara">
  <img src="https://img.shields.io/badge/arch-x86__64-d946ef?style=for-the-badge&labelColor=1e1b4b" alt="x86_64">
</p>

<p align="center">
  <a href="#-download--install">Download</a> · <a href="#-whats-inside">Features</a> · <a href="#-branding">Branding</a> · <a href="#-build-and-usage">Build</a>
</p>

> **Alyss is a small, opinionated Fedora bootc image for a Wayland desktop.**
> It ships Niri and Mandara Shell, native Steam and gaming tools, the signed OGC
> kernel, full codecs, Homebrew, and a single update screen for the whole system.
> It keeps the GNOME desktop stack out of the image.

## 📊 Stats & Activity

| ⭐ Stars | 🍴 Forks | 👁 Watchers | 📝 Commits | 🐛 Open issues | 📦 Repo size | 🕒 Last commit |
|:--:|:--:|:--:|:--:|:--:|:--:|:--:|
| <img src="https://img.shields.io/github/stars/5aether/alyss?style=flat-square&color=8b5cf6" alt="Stars"> | <img src="https://img.shields.io/github/forks/5aether/alyss?style=flat-square&color=7c3aed" alt="Forks"> | <img src="https://img.shields.io/github/watchers/5aether/alyss?style=flat-square&color=6d28d9" alt="Watchers"> | <img src="https://img.shields.io/github/commit-activity/t/5aether/alyss?style=flat-square&color=a855f7&label=commits" alt="Commits"> | <img src="https://img.shields.io/github/issues/5aether/alyss?style=flat-square&color=f472b6" alt="Open issues"> | <img src="https://img.shields.io/github/repo-size/5aether/alyss?style=flat-square&color=a78bfa" alt="Repo size"> | <img src="https://img.shields.io/github/last-commit/5aether/alyss?style=flat-square&color=c084fc" alt="Last commit"> |

<p align="center">
  <a href="https://github.com/5aether/alyss/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/5aether/alyss/build.yml?style=flat-square&label=image%20build&color=8b5cf6&labelColor=1e1b4b" alt="Image build"></a>
  <a href="https://github.com/5aether/alyss/actions/workflows/build-iso.yml"><img src="https://img.shields.io/github/actions/workflow/status/5aether/alyss/build-iso.yml?style=flat-square&label=installer%20ISO&color=a855f7&labelColor=1e1b4b" alt="Installer ISO build"></a>
</p>

## 🚀 Download & Install

There are two ways to get Alyss. Pick the one that fits your computer.

| Path | Best for |
|:--|:--|
| **[Rebase a bootc system](#option-1--rebase-a-bootc-system)** | You already run Fedora Silverblue, Kinoite, Bazzite, Bluefin, Aurora or Alyss. |
| **[Installer ISO](#option-2--installer-iso)** | A clean install on a new computer or a normal (non-bootc) Fedora system. |
| **[Build it locally](#-build-and-usage)** | Testing changes before they are published. |

### Option 1 — Rebase a bootc system

Back up your files first. A switch replaces the operating system but keeps your
home directory. You can return to the old image with `sudo bootc rollback`.

**Generic image** — AMD, Intel and other x86_64 hardware:

```bash
sudo bootc switch ghcr.io/5aether/alyss:latest
sudo systemctl reboot
```

**NVIDIA image** — GeForce RTX 20/30/40/50 and GTX 16 series:

```bash
sudo bootc switch ghcr.io/5aether/alyss-nvidia:latest
sudo systemctl reboot
```

Both images are signed with the repository cosign key. Check a pull with:

```bash
cosign verify --key https://raw.githubusercontent.com/5aether/alyss/main/cosign.pub \
  ghcr.io/5aether/alyss:latest
```

### Option 2 — Installer ISO

The Alyss installer is a **light network installer**. The ISO does not contain
the system image. It starts Anaconda, and Anaconda downloads the current image
from GHCR during the install. The installed system then tracks that image for
updates. You need a network connection during the install.

1. Open the latest green run of
   [Build installer ISO](https://github.com/5aether/alyss/actions/workflows/build-iso.yml).
2. Download one of the artifacts:
   - `alyss-installer-iso-generic` → `Alyss-Installer-Generic.iso`
   - `alyss-installer-iso-nvidia` → `Alyss-Installer-NVIDIA.iso`
3. Extract the zip and check the checksum:

   ```bash
   sha256sum -c Alyss-Installer-Generic.iso.sha256
   ```

4. Write the ISO to a USB drive. Check the device name with `lsblk` first.

   ```bash
   sudo dd if=Alyss-Installer-Generic.iso of=/dev/sdX bs=4M status=progress oflag=sync
   ```

You can also open the ISO with **Fedora Media Writer**. If the workflow
artifacts have expired, run **Build installer ISO** again with
`workflow_dispatch`.

### First boot

On the first boot with network access, Alyss installs **Bazaar**, **Flatseal**
and **DistroShelf** from Flathub. The helper retries in the background until
Flathub is reachable, so an offline first boot still works. Open **Alyss
Update** later to update the system image, Flatpak apps and Homebrew together.

## 🪐 What's inside

<p align="center">
  <img src="https://img.shields.io/badge/Niri-8b5cf6?style=flat-square&labelColor=1e1b4b" alt="Niri">
  <img src="https://img.shields.io/badge/Mandara%20Shell-a855f7?style=flat-square&labelColor=1e1b4b" alt="Mandara Shell">
  <img src="https://img.shields.io/badge/Kitty-7c3aed?style=flat-square&labelColor=1e1b4b" alt="Kitty">
  <img src="https://img.shields.io/badge/Fastfetch-c084fc?style=flat-square&labelColor=1e1b4b" alt="Fastfetch">
  <img src="https://img.shields.io/badge/Plymouth-d946ef?style=flat-square&labelColor=1e1b4b" alt="Plymouth">
  <img src="https://img.shields.io/badge/Flatpak-8b5cf6?style=flat-square&labelColor=1e1b4b" alt="Flatpak">
  <img src="https://img.shields.io/badge/Distrobox-a855f7?style=flat-square&labelColor=1e1b4b" alt="Distrobox">
  <img src="https://img.shields.io/badge/Podman-7c3aed?style=flat-square&labelColor=1e1b4b" alt="Podman">
  <img src="https://img.shields.io/badge/Skwir-c084fc?style=flat-square&labelColor=1e1b4b" alt="Skwir">
  <img src="https://img.shields.io/badge/Steam-d946ef?style=flat-square&labelColor=1e1b4b" alt="Steam">
  <img src="https://img.shields.io/badge/OGC%20kernel-8b5cf6?style=flat-square&labelColor=1e1b4b" alt="OGC kernel">
  <img src="https://img.shields.io/badge/NVIDIA%20open-a855f7?style=flat-square&labelColor=1e1b4b" alt="NVIDIA open">
  <img src="https://img.shields.io/badge/Secure%20Boot-7c3aed?style=flat-square&labelColor=1e1b4b" alt="Secure Boot">
  <img src="https://img.shields.io/badge/Homebrew-c084fc?style=flat-square&labelColor=1e1b4b" alt="Homebrew">
</p>

| Area | Highlights |
|:--|:--|
| **Desktop** | **Niri** Wayland compositor, **Mandara Shell**, **Kitty** with the Mandara Corniche palette, **Fastfetch** with the Alyss logo, **greetd** + Mandara Login, and an **Alyss Plymouth** boot splash with the AlyssLinux logo. |
| **Apps** | **Bazaar**, **Flatseal** and **DistroShelf** from Flathub; **Distrobox**, **Podman** and **Skopeo** on the host; **Skwir** as the only file manager with all drive and network backends; **GParted** and **GNOME Disks**; **GNOME Keyring**, `libsecret` and **Seahorse**. |
| **Gaming** | Native **Steam**, **GameMode**, **MangoHud**, **Gamescope**, **NTSYNC**, GPU firmware and CPU microcode. `ujust` setups for **Content Manager**, **No Hesi**, **Handbrake** and **Deadband**. **Easy Anti-Cheat** readiness checks. |
| **Kernel** | Signed **OGC kernel** from Universal Blue, signed **NVIDIA open driver** in the NVIDIA image, **Secure Boot** key enrollment, and **RPM Fusion** full codecs. |
| **Updates** | **Alyss Update** TUI for the system image, Flatpak apps and Homebrew. **bootc** handles image updates and rollback. New images build every day at 10:00 UTC. |

## 🎨 Branding

<p align="center">
  <b>Alyss Linux</b> is the main mark. Every icon is a PNG with a transparent background.
</p>

| Alyss Linux | Alyss Alt | Alyss | Alyss Dots | Alyss Minimal |
|:--:|:--:|:--:|:--:|:--:|
| <img src="src/branding/AlyssLinux.png" width="180" alt="Alyss Linux"> | <img src="src/branding/AlyssAlt.png" width="110" alt="Alyss Alt"> | <img src="src/branding/Alyss.png" width="110" alt="Alyss"> | <img src="src/branding/AlyssDots.png" width="190" alt="Alyss Dots"> | <img src="src/branding/AlyssMinimal.png" width="110" alt="Alyss Minimal"> |

**AlyssAlt** is the **Alyss Update** icon. The source images live in
`src/branding/`. The build keeps RGBA transparency and writes all icon sizes to
`/usr/share/icons/hicolor/*/apps/` and `/usr/share/pixmaps/`.

---

## 📚 Documentation

<details>
<summary><b>📦 Repository layout</b></summary>

```
Containerfile                  Modular image build (one RUN layer per module)
image.env                      Image name, description and build defaults
modules/                       Build modules, each with one responsibility
  05-branding.sh               Alyss identity and logo, version derived from the Fedora base
  10-system.sh                 Base upgrade, audio, network, drives, SMB/NFS, Bluetooth, power, FUSE, Flatpak, fonts, tools
  11-plymouth.sh               Plymouth boot splash with the AlyssLinux logo
  12-codecs.sh                 RPM Fusion, full ffmpeg, GStreamer plugins and all codecs
  13-distrobox.sh              Distrobox, Podman and Skopeo
  14-disk-tools.sh             GParted, GNOME Disks and the lxpolkit agent
  15-ogc-kernel.sh             Universal Blue signed OGC kernel
  16-nvidia.sh                 Universal Blue signed NVIDIA open driver (NVIDIA image only)
  18-keyrings.sh               GNOME Keyring, libsecret and Seahorse
  20-niri.sh                   Niri, Wayland stack, portals, kitty and tools
  22-gaming.sh                 Steam, GameMode, MangoHud, Gamescope, GPU firmware, microcode
  25-skwir.sh                  Skwir file manager with all helpers and drive/network backends
  30-mandara.sh                Latest Mandara release RPM, checked and verified at build time
  35-homebrew.sh               Homebrew dependencies and setup service from Universal Blue
  40-integrations.sh           System files, login manager, services, user defaults
  90-finalize.sh               Remove all repositories, docs, translations, caches and logs
src/handbrake/handbrake.c      Handbrake USB bridge source, built in a throwaway stage
src/branding/                  Source PNG logos with transparent background (Alyss, AlyssAlt, AlyssDots, AlyssLinux, AlyssMinimal)
files/                         Files copied into the image root (/)
  usr/bin/alyss-update         Update TUI: system image, Flatpak apps and Homebrew apps (responsive, GTK4 accent)
  usr/share/applications/alyss-update.desktop  Alyss Update desktop entry (opens in kitty)
  usr/share/icons/hicolor/     Lossless PNG Alyss icons in all sizes (apps/alyss*.png)
  usr/share/pixmaps/           256 px PNG icons and distributor-logo.png
  etc/niri/config.kdl          Default Niri configuration
  etc/skel/.config/niri/       Per-user Niri config that includes Mandara's drop-in
  etc/xdg/kitty/kitty.conf     Default kitty config shared by all users
  etc/xdg/kitty/themes/mandara.conf  Mandara Corniche palette for kitty
  etc/greetd/config.toml       greetd runs Mandara Login (in cage)
  etc/mandara/greeter.toml     Mandara Login defaults
  etc/xdg-desktop-portal/niri-portals.conf  Portal priority for Niri and Skwir
  etc/xdg/mimeapps.list        Skwir as the default folder handler
  etc/fastfetch/config.jsonc   fastfetch config with the Alyss logo and Mandara palette colors
  etc/systemd/system/greetd.service.d/50-mandara-console.conf
  usr/bin/ujust                Run the installed ujust recipes
  usr/libexec/eac/check-anticheat.sh  Easy Anti-Cheat readiness checks
  usr/libexec/alyss/           Setup scripts for the gaming ujust commands
  usr/lib/systemd/system/handbrake.service  Handbrake joystick service
  usr/lib/udev/rules.d/70-handbrake.rules  Handbrake joystick access rule
  usr/lib/modules-load.d/uinput.conf  Load uinput at boot
  usr/lib/bootc/kargs.d/10-fortnite-eac.toml  Easy Anti-Cheat kernel arguments
  usr/lib/bootc/kargs.d/20-plymouth.toml  Boot splash kernel arguments
  usr/share/plymouth/themes/alyss/  Alyss Plymouth theme and logo
  usr/share/ublue-os/justfile  ujust recipe imports
  usr/share/ublue-os/just/10-eac.just  ujust EAC recipes
  usr/share/ublue-os/just/20-gaming.just  ujust gaming recipes
  usr/share/alyss/nohesi/      No Hesi and Content Manager runtime files
  usr/share/flatpak/remotes.d/flathub.flatpakrepo  Flathub system remote
  usr/share/flatpak/preinstall.d/bazaar.preinstall  Bazaar preinstall list
  usr/share/flatpak/preinstall.d/flatseal.preinstall  Flatseal preinstall list
  usr/share/flatpak/preinstall.d/distroshelf.preinstall  DistroShelf preinstall list
  usr/libexec/alyss/flatpak-preinstall  First-boot Bazaar, Flatseal and DistroShelf install helper with online retry
  usr/lib/systemd/system/flatpak-preinstall.service  First-boot Flatpak preinstall service
  usr/lib/tmpfiles.d/mandara.conf
  usr/share/alyss/fastfetch-logo.txt  Alyss ASCII art for fastfetch
disk/disk.toml                 bootc-image-builder disk image config
installer/Containerfile        Anaconda live installer environment for the network ISOs
Justfile                       Local build, rechunk, VM/network ISO and lint recipes
.github/workflows/             Image and installer ISO builds
```

</details>

<details>
<summary><b>🧱 Base image</b></summary>

**Base:** `quay.io/fedora/fedora-bootc:45` (Fedora 45, minimal bootc image).

- Universal Blue's minimal image (`ghcr.io/ublue-os/base-main`) was retired on
  14 December 2026. Its remaining `*-main` images are Silverblue (GNOME) and
  Kinoite (KDE), and its end-user images include full desktops.
- The official minimal Fedora bootc image is actively maintained, signed and
  built for bootc. It avoids GNOME and KDE desktop stacks, extra compositors
  and unnecessary applications.
- The base already includes systemd, bootc, dnf5, rpm-ostree tooling,
  NetworkManager, polkit, sudo and a Fedora kernel (replaced by the signed OGC
  kernel in Alyss). It has no display manager, compositor, desktop environment,
  PipeWire or portals.
- RPM Fusion Free and Nonfree are used only during the build for Steam,
  `libdvdcss` and the full codecs. Module 90 removes all package repositories
  from the final image; updates come from the bootc image.
- `bootc-fetch-apply-updates.timer` is masked. New images are built every day
  at 10:00 UTC and the user installs them with `alyss-update` or
  `sudo bootc upgrade`. Rollback is handled by bootc as usual.
- `rpm-ostree` and `dnf5` are available at build time; runtime package layering
  is not the intended way to customise the image.
- Alyss uses RPM Fusion for the full codecs and hardware video drivers. `ujust`
  is available for Alyss recipes; the full Universal Blue recipe set is not
  included. Alyss adds the Universal Blue signed OGC kernel and NVIDIA open
  driver.

</details>

<details>
<summary><b>🛠️ How the modules are organised</b></summary>

Each `modules/NN-*.sh` script runs in its own `RUN` step in the Containerfile
with a bind-mounted build context. A module only touches its own concern:

- **05-branding**: replaces the Fedora identity with Alyss in `os-release`,
  release files and the console issue banner. It keeps `ID_LIKE=fedora` so
  Fedora tools, dnf and Mandara continue to detect the Fedora family.
- **10-system**: upgrades all packages from the Fedora repositories
  (`dnf5 upgrade -y --refresh`), then installs packages shared by every session,
  including Wi-Fi, WWAN and Bluetooth networking (`NetworkManager-wifi`,
  `wpa_supplicant`, `iw`, `NetworkManager-wwan`, `ModemManager`,
  `NetworkManager-bluetooth`), drive and filesystem tools (`udisks2`,
  `libblockdev-lvm`, `libblockdev-btrfs`, `e2fsprogs`, `btrfs-progs`,
  `xfsprogs`, `dosfstools`, `exfatprogs`, `f2fs-tools`, `ntfs-3g`,
  `cryptsetup`, `lvm2`, `mdadm`), and SMB/NFS sharing (`samba`, `samba-client`,
  `cifs-utils`, `nfs-utils`). It also installs FUSE 2 and FUSE 3 (`fuse`,
  `fuse-libs`, `fuse3`, `fuse3-libs`) so AppImages run for all users, `flatpak`
  for Flathub applications, Python for the game setup scripts, `usbutils` and
  `libusb1` for the Handbrake bridge, and `just` for `ujust`. The build fails if
  a drive or network package or command is missing. Keyring packages are in
  module 18.
- **11-plymouth**: installs Plymouth with the Fedora spinner theme and an Alyss
  theme whose logo below the spinner is `src/branding/AlyssLinux.png`. It sets
  `Theme=alyss`, adds the dracut Plymouth module and checks the theme files. The
  initramfs with Plymouth is built later in module 15.
- **12-codecs**: installs RPM Fusion Free and Nonfree (and the Free tainted
  repository), replaces the restricted codec packages with the full RPM Fusion
  builds and installs all codecs. See the codecs section below.
- **13-distrobox**: installs `distrobox`, `podman` and `skopeo` and checks them
  for every user. DistroShelf uses these host tools.
- **14-disk-tools**: installs `lxpolkit`, `gparted` and `gnome-disk-utility` and
  checks all three commands. GParted needs a PolicyKit authentication agent;
  `lxpolkit` fills that role without pulling GNOME Shell and GDM into the
  image. The module fails if GDM, GNOME Shell, GNOME Control Center, GNOME
  Session, GNOME Settings Daemon or Evolution Data Server is installed. GNOME
  Disks is the only GNOME desktop app in the image.
- **15-ogc-kernel**: replaces the Fedora kernel with the signed OGC kernel,
  verifies its signature, checks the BPF LSM and builds the initramfs. It also
  installs the tools used by the Secure Boot and EAC checks (`mokutil`,
  `sbsigntools`, `openssl`, `kmod` and `tpm2-tools`). Old kernel module files
  are removed before the OGC kernel is installed so only its modules remain.
- **16-nvidia**: adds the signed NVIDIA open driver and its signed modules in
  the NVIDIA image, rebuilds the initramfs and checks all five module
  signatures. In the generic image it does nothing and fails if NVIDIA modules
  are present.
- **18-keyrings**: installs `gnome-keyring`, `gnome-keyring-pam`, `libsecret`
  and `seahorse` and checks them. Skwir, the portals and other apps share this
  keyring, and Seahorse manages it.
- **20-niri**: the compositor and its Wayland/portal dependencies.
- **22-gaming**: native Steam, GameMode, MangoHud, Gamescope, GPU firmware and
  CPU microcode. It enables GameMode's user service and disables weak
  dependencies so Steam does not pull in the GNOME Shell appindicator
  extension.
- **25-skwir**: installs `skwir-full` from Skwir's Fedora repository with its
  GVfs and remote backends, checks its files, helpers and drive/network tools,
  enables Avahi for nearby servers and removes other file managers. Skwir is the
  only file manager.
- **30-mandara**: checks GitHub for the latest Mandara release, verifies the
  RPM with the release's `SHA256SUMS` and installs it. No version is pinned.
- **35-homebrew**: copies Homebrew from Universal Blue's `ublue-os/brew`
  image, installs the packages Homebrew needs, enables the setup service and
  masks the automatic update timers.
- **40-integrations**: declarative files, login manager, services (including
  `flatpak-preinstall.service` for Bazaar, Flatseal and DistroShelf and
  `handbrake.service`), removal of other app stores, masking of
  `bootc-fetch-apply-updates.timer` and the per-user defaults generated with
  `mandara setup`.
- **90-finalize**: removes every package repository and RPM Fusion signing
  key, then removes package manager caches, logs, documentation, man pages,
  translations, Python bytecode, temporary files and `/boot` state. The final
  image has no package repositories.

</details>

<details>
<summary><b>🔄 Updates and Alyss Update</b></summary>

A GitHub Actions workflow builds both images every day at 10:00 UTC
(`.github/workflows/build.yml`). Each build starts with `dnf5 upgrade -y
--refresh`, installs the latest packages from Fedora and RPM Fusion, resolves
the latest Mandara GitHub release, and pulls the newest Universal Blue kernel,
NVIDIA and Homebrew images. Dependabot checks the GitHub Actions daily at 10:00
UTC and Renovate updates the pinned cosign version.

Automatic updates in the image are disabled (`bootc-fetch-apply-updates.timer`,
`brew-update.timer` and `brew-upgrade.timer` are masked), so the user decides
when to update:

- **Alyss Update** (`alyss-update`) opens in kitty from the desktop entry
  **Alyss Update** ("Update all of your system in a second."). It shows every
  update source: the system image (all RPM packages, kernel, drivers and
  Mandara), Flatpak apps (system and user) and Homebrew apps. All sources are
  selected by default; press Enter to update all of them.
- `alyss-update --yes` updates all sources without the menu and
  `alyss-update --list` shows the sources. Run it as your normal user; it asks
  for sudo when needed.
- The menu follows the terminal size, including when the window is resized. It
  takes its accent color from the GTK4 portal setting
  (`org.freedesktop.appearance accent-color`), so it follows Mandara Shell.
- `sudo bootc upgrade` updates only the system image.

After a system image update, reboot to start the new image. Kitty is the only
terminal and Niri opens it with `Mod+T`.

</details>

<details>
<summary><b>🎬 Codecs and RPM Fusion</b></summary>

`modules/12-codecs.sh` installs the RPM Fusion Free and Nonfree release
packages and the Free tainted repository for the build. Module 90 removes all
package repositories from the final image. The script replaces Fedora's
restricted codec libraries with the full RPM Fusion builds and installs all
codecs:

- `ffmpeg` with `libx264` and `libx265` (replaces the `ffmpeg-free` and
  `libav*-free` libraries with `--allowerasing`).
- `gstreamer1-plugins-bad-freeworld`, `gstreamer1-plugins-ugly`,
  `gstreamer1-plugins-good`, `gstreamer1-plugins-good-extras`,
  `gstreamer1-plugins-bad-free`, `gstreamer1-plugins-bad-free-extras`,
  `gstreamer1-plugin-openh264` (with the `openh264` library from Fedora's
  OpenH264 repository), `gstreamer1-plugin-dav1d` and `gstreamer1-svt-vp9`.
  Fedora 45's `gstreamer1-plugins-bad-free` provides the VA-API plugin.
- `fdk-aac` (replaces `fdk-aac-free`).
- `libheif-freeworld` for HEVC, H.264 and H.265 images in HEIF and AVIF files.
- `mesa-va-drivers-freeworld`, `mesa-vulkan-drivers-freeworld` and
  `intel-media-driver` for hardware H.264 and H.265 decode on AMD and Intel GPUs.
- `pipewire-codec-aptx` for Bluetooth aptX audio and `libdvdcss` for DVDs.

The build fails if any free codec package remains or a codec is missing.

Optional packages can be added as a new module (for example
`modules/50-optional.sh`) without touching the other modules.

The layers are build cache and image layers, not independently updated
components. bootc updates and rollbacks replace the whole image. Splitting the
build into modules makes changes rebuild fewer layers and keeps each package set
easy to inspect; it does not make OCI layers separately updatable. Use
`just rechunk` (chunkah) to split the published image into smaller layers for
better resumability, as in the build workflow.

</details>

<details>
<summary><b>📦 Flatpak, Flathub, Bazaar, Flatseal and DistroShelf</b></summary>

Alyss installs `flatpak` in `modules/10-system.sh`. Flathub is preconfigured as
a system-wide remote by `/usr/share/flatpak/remotes.d/flathub.flatpakrepo`
(from `https://dl.flathub.org/repo/flathub.flatpakrepo`). Flatpak adds the
remote automatically on first use, so every user can install applications with:

```bash
flatpak install flathub <app-id>
flatpak remotes --system
```

**Bazaar** (`io.github.kolunmi.Bazaar`) is the only app store. **Flatseal**
(`com.github.tchx84.Flatseal`) is the Flatpak permissions manager.
**DistroShelf** (`com.ranfdev.DistroShelf`) is the graphical manager for
Distrobox containers. All three are Flatpak applications, so they are not baked
into the read-only image. On first boot, `flatpak-preinstall.service` runs
`/usr/libexec/alyss/flatpak-preinstall`. The helper waits until Flathub is
reachable, repairs the Flathub system remote if needed, and runs `flatpak
preinstall -y` until every requested app is installed. That includes an
offline first boot: the service retries in the background and does not block
boot. Flatpak records each app's preinstalled state, so if the user later
removes Bazaar, Flatseal or DistroShelf, the helper does not install it again.
The files `/usr/share/flatpak/preinstall.d/bazaar.preinstall`,
`/usr/share/flatpak/preinstall.d/flatseal.preinstall` and
`/usr/share/flatpak/preinstall.d/distroshelf.preinstall` tell Flatpak to install
these apps from Flathub for all users. Keep these files: removing one makes
`flatpak preinstall` uninstall that app. Fedora's Flatpak remote service
(`flatpak-add-fedora-repos.service`) is disabled and masked, so Flathub is the
only remote. Other app-store packages (`gnome-software`, `gnome-packagekit`,
`plasma-discover`, `dnfdragora`, `apper`, `pamac`) are removed if present, and
the build fails if any remain.

The portals from `modules/20-niri.sh` (`xdg-desktop-portal`,
`xdg-desktop-portal-gnome` and `xdg-desktop-portal-gtk`) provide file pickers,
screen sharing and other desktop services for Flatpak applications. The
portal priority for Niri is set in `/etc/xdg-desktop-portal/niri-portals.conf`;
see the Skwir section below. The minimal Fedora bootc base has no Flatpak
packages and no Flathub remote.

</details>

<details>
<summary><b>📁 Skwir and portals</b></summary>

Skwir is installed from its Fedora repository as a binary RPM. The build runs
`dnf install https://skwir.org/rpm/fedora/own/skwir-repository.rpm` and then
`dnf install skwir-full` together with its drive and network packages. The
repository index and packages are GPG-checked. Skwir is the only file manager:
`modules/25-skwir.sh` removes other file manager packages if they are present
and fails the build if any remain. `/etc/xdg/mimeapps.list` makes Skwir the
default handler for folders.

Skwir uses GVfs, udisks2 and the Samba/CIFS/NFS tools for drives, network
locations, phones, cameras and Apple devices. The image installs and checks
these packages: `skwir-full`, `gvfs`, `gvfs-client`, `gvfs-fuse`, `gvfs-smb`,
`gvfs-nfs`, `gvfs-mtp`, `gvfs-gphoto2`, `gvfs-afc`, `udisks2`, `fuse-sshfs`,
`rsync`, `rclone`, `fuse3`, `avahi`, `wsdd`, `samba`, `samba-client` and
`cifs-utils`. The build checks the GVfs helpers, including the udisks2 volume
monitor that lists mounted and unmounted drives, and the command-line tools.
`avahi-daemon.service` is enabled for nearby servers. Fedora 45 does not ship
`gvfs-afp` or `gvfs-archive`, so those two backends are not available. Samba's
server package is installed; `smb.service` is not enabled by default. Local
mounts appear in Skwir's sidebar at `/`, `/home`, `/boot`, `/run/media`,
`/media` and `/mnt`; mounts at other paths are not shown by Skwir 0.11.0.

Skwir ships `skwir.portal`, a FileChooser backend for open and save dialogs,
including downloads. `/etc/xdg-desktop-portal/niri-portals.conf` sets the
backend order for the Niri session:

- `FileChooser`: `skwir`, then `gtk` as fallback.
- `ScreenCast` and `Screenshot`: `gnome`. Niri has no portal backend of its
  own; it provides the screen cast interface that the GNOME portal uses.
- `Access` and `Notification`: `gtk`, because the GNOME portal does not work
  for these on Niri.
- Default fallback: `gnome`, then `gtk`.
- `Secret`: `oo7-portal`, then `gnome-keyring`; Alyss installs `gnome-keyring`.

Fedora 45 has no GTK4 portal package, so the GTK portal in Fedora
(`xdg-desktop-portal-gtk`) is the fallback. Skwir's settings can still write a
user portal config in `~/.config/xdg-desktop-portal/`, which takes priority
over the system file.

</details>

<details>
<summary><b>🎮 Gaming</b></summary>

Alyss installs native Steam, not Flatpak Steam. The game setup commands use the
Steam library and Proton prefix in the user's home. The gaming packages are
chosen for AMD, Intel and NVIDIA systems:

- `steam` and `steam-devices` from RPM Fusion nonfree and Fedora.
- `gamemode`: CPU governor and priority tweaks while a game runs. The
  `gamemoded` user service is enabled for all users.
- `mangohud`: FPS and hardware overlay. Set `MANGOHUD=1` in
  `~/.config/nohesi-linux/config` to show it.
- `gamescope`: micro-compositor with scaling and frame limiting.
- `ntsync-autoload`: loads the NTSYNC kernel module at boot for Wine and
  Proton.
- `amd-gpu-firmware`, `intel-gpu-firmware`, `amd-ucode-firmware` and
  `microcode_ctl`: GPU firmware and CPU microcode updates.

The NVIDIA image also gets the signed NVIDIA open driver from
`ghcr.io/ublue-os/akmods-nvidia-open:ogc-45`. Both images keep Mesa and the
AMD/Intel firmware, so laptops with an integrated GPU work too.

### Content Manager and No Hesi

Two `ujust` commands set up Assetto Corsa with Content Manager or No Hesi
Launcher:

```bash
ujust setup-content-manager
ujust setup-no-hesi
```

Steam must be installed and Assetto Corsa must be started once from Steam
before these commands run. Both commands are safe to run again. They do these
steps:

- Find the latest GE-Proton release on GitHub, download it into the Steam
  compatibility tools folder, and apply the wintrust fix that No Hesi and
  Custom Shaders Patch need.
- Copy Microsoft's `d3dcompiler_47.dll` into the game prefix.
- Install the commands `nohesi-launcher`, `ac-content-manager` and
  `nohesi-repair` in `~/.local/bin`, with menu entries and icons.
- Set Assetto Corsa to use the newest installed GE-Proton release in Steam.
  `setup-no-hesi` sets the Steam start options to `nohesi-launcher %command%`;
  `setup-content-manager` sets `ac-content-manager %command%` unless No Hesi
  Launcher is already set.
- Remove the download cache when the command finishes.

`setup-content-manager` downloads Content Manager and installs it as
`AssettoCorsa.exe` (the original is saved as `AssettoCorsa.exe.bak`). It also
downloads **Custom Shaders Patch 0.3.1** from `acstuff.club` and installs
`dwrite.dll` and the `extension` folder next to `acs.exe`.

`setup-no-hesi` installs the Microsoft WebView2 runtime and No Hesi Launcher in
the game prefix, sets the Windows version registry entries for WebView2 and the
launcher, and repairs the CSP cache if it exists. The No Hesi Launcher installs
or updates Custom Shaders Patch on its first start.

The No Hesi scripts use the Steam folder, the game library and the Proton
prefix from the current user. They work with Assetto Corsa in any Steam library.
The launchers and setup commands use the newest installed GE-Proton release
(the setup commands check GitHub for the latest release), so the wintrust fix
stays active. When no GE-Proton build is installed, they fall back to the
Proton build that last ran the prefix. The runtime files come from
`/usr/share/alyss/nohesi/`. Read `common.sh` and the desktop entries there for
the details.

### Handbrake

A USB handbrake is exposed as a normal joystick called **Handbrake**. The
service starts at boot, before anyone logs in. It creates the Handbrake joystick
at start and waits for the USB device, so the joystick is always there, even
when the handbrake is not connected or not in use.

```bash
ujust setup-handbrake
ujust setup-handbrake 1021:1888
```

Without an argument, the command shows the full `lsusb` list and asks for the
device ID (for example `1021:1888`). It checks that the ID is in the list, asks
for confirmation, then writes:

- `/etc/handbrake.conf` with the selected device ID.
- `/etc/udev/rules.d/70-handbrake.rules` with the matching USB rule and the
  rules for `/dev/uinput` and the Handbrake joystick.

The root helper reloads udev, loads `uinput` (it also loads at boot from
`/usr/lib/modules-load.d/uinput.conf`) and restarts `handbrake.service`. The
service is enabled in the image, so the setup works from the next boot too.
The bridge binary is built from `src/handbrake/handbrake.c` during the image
build and needs `libusb1` at runtime.

The bridge reads the first interrupt IN endpoint of the selected device. It
supports single-axis handbrakes with a button byte followed by a 16-bit
little-endian axis (3 or more bytes, optional second axis in bytes 3 and 4) or
a single 8-bit axis (2-byte report). It scales full 16-bit axes to the
joystick range when a device reports values above 32767. The joystick is named
`Handbrake` in the kernel, in the service and in the logs.

In Assetto Corsa, open **Options > Controls > Handbrake**, pull the lever and
choose **Handbrake axis X**. If the brake works backwards, turn on **Invert**.

### Deadband

```bash
ujust setup-deadband
```

[Deadband](https://github.com/broroeror/deadband) is a configuration app for
supported GameSir controllers, the Logitech G502 X and some Glorious and Razer
mice. The command downloads the latest x86_64 AppImage from the Deadband
releases, installs it in `~/.local/share/deadband/Deadband.AppImage`, adds the
`deadband` command, the menu entry and the icon, and removes the download. The
AppImage includes Python, Qt and hidapi, so no Python packages are needed.

The command also downloads Deadband's udev rules for its supported devices
(GameSir, Logitech G502 X, Glorious and Razer) and installs them in
`/etc/udev/rules.d/` with `pkexec`. The rules use the `uaccess` tag and the
`70-` prefix, so they sort before `73-seat-late.rules` and give the local
session user access without running Deadband as root. If the rule step is
skipped, Deadband still starts; run the command again to install the rules,
then unplug and reconnect the device once.

</details>

<details>
<summary><b>🍺 Homebrew</b></summary>

Alyss includes Homebrew from Universal Blue's `ghcr.io/ublue-os/brew:latest`
image. The build copies its system files into the image, and the build
workflow verifies the image signature with Universal Blue's cosign key.
`modules/35-homebrew.sh` installs the packages Homebrew needs (`gcc`,
`gcc-c++`, `make`, `patch`, `pkgconf-pkg-config`, `git`, `file`, `procps-ng`
and `zstd`). `curl` is already in the base image.

On first boot, `brew-setup.service` unpacks the bundled Homebrew tarball into
`/home/linuxbrew/.linuxbrew` and gives it to user ID 1000. The login shell
scripts add Homebrew to `PATH`, with system binaries kept first. The
`brew-update.timer` and `brew-upgrade.timer` timers are masked, so Homebrew
does not update in the background. `alyss-update` runs `brew update` and
`brew upgrade` when the user asks. Run `brew` as a normal user, not as root.

</details>

<details>
<summary><b>🔐 OGC kernel, NVIDIA and Secure Boot</b></summary>

Alyss uses the **OGC kernel** from the Open Gaming Collective in both images.
The **NVIDIA open driver** is built and signed by **Universal Blue** and is in
the NVIDIA image only. Universal Blue signs the kernel and modules with its
kernel signing key (`4E:5C:68:47:4C:B1:33:FD:89:84:D9:59:97:62:CE:CE:91:00:C3:E6:CD:8A:97:09:AE:AA:BD:85:DD:9E:70:D1`).
The OGC kernel is the only kernel in both images. `modules/15-ogc-kernel.sh`
removes the Fedora kernel and fails the build if any other kernel remains.

The kernel comes from `ghcr.io/ublue-os/akmods:ogc-45`. The NVIDIA driver and
its modules come from `ghcr.io/ublue-os/akmods-nvidia-open:ogc-45`, so the
signed NVIDIA modules always match the installed kernel. The public key and
support files come from the common akmods image (`ublue-os-akmods-addons`). The
build verifies the kernel signature with `sbverify` against Universal Blue's
certificate in both images. The NVIDIA build also checks that every NVIDIA
module is signed by Universal Blue's key. The build workflow verifies the
cosign signature of the akmods and Homebrew images with Universal Blue's image
key before it builds Alyss. No module is signed locally.

These packages are published for **x86_64 only**, so the image build requires
x86_64. NVIDIA Open supports GeForce RTX 20, 30, 40 and 50 series and GTX 16
series (Turing and newer). Older cards are not supported by the NVIDIA image.

`/usr/lib/alyss/variant` marks the image type (`generic` or `nvidia`). In the
generic image, `ujust check-anticheat` skips the NVIDIA module check because
the image has no NVIDIA driver. All other checks, including the signed OGC
kernel and the signed loaded modules, run in both images.

Secure Boot uses the Fedora shim and GRUB from the base image and Universal
Blue's key as a Machine Owner Key (MOK). The key is installed at
`/etc/pki/akmods/certs/akmods-ublue.der`. All commands are `ujust` recipes. To
use Secure Boot:

1. Install Alyss with Secure Boot disabled in the firmware. An installed system
   cannot boot the OGC kernel until the Universal Blue key is enrolled. To
   switch an existing system with Secure Boot enabled, enroll the key first or
   disable Secure Boot for the switch.
2. On the installed system, run `ujust enroll-secure-boot-key`. This imports
   Universal Blue's key. The enrollment password is `universalblue`.
3. Reboot. In MOK Manager choose **Enroll MOK**, continue, confirm, and enter
   `universalblue`.
4. Enable Secure Boot in the firmware and boot Alyss.
5. Run `ujust check-anticheat` to check all Easy Anti-Cheat Linux v2
   requirements.

`ujust check-anticheat` runs the full readiness check: Secure Boot, MOK keys
(only well-known keys, and the Universal Blue key is enrolled), TPM 2.0,
measured boot, OGC kernel (running and only kernel), kernel and NVIDIA module
signatures (NVIDIA image only), loaded module signatures, IOMMU with
passthrough disabled, kernel lockdown in integrity mode, kexec disabled and the
BPF LSM. If the EAC kernel arguments are missing,
`ujust check-anticheat --set-kargs` sets them for the next boot.
`ujust check-anticheat --unset-kargs` removes them again, but keeps
`intel_iommu=on` when VFIO passthrough is configured. Both commands show the
`rpm-ostree kargs` command and ask for confirmation first. The check script is
`/usr/libexec/eac/check-anticheat.sh`; the recipes are in
`/usr/share/ublue-os/just/10-eac.just`.

For Fortnite (Easy Anti-Cheat Linux v2), Alyss sets the four required kernel
arguments in `/usr/lib/bootc/kargs.d/10-fortnite-eac.toml`:
`lockdown=integrity`, `sysctl.kernel.kexec_load_disabled=1`,
`iommu.passthrough=0` and `intel_iommu=on`. Secure Boot, TPM 2.0 and IOMMU
must also be enabled in the firmware. Easy Anti-Cheat accepts only recognized
MOKs, so do not enroll other keys (for example a key from another distribution)
on the same computer.

</details>

<details>
<summary><b>🏷️ Branding and version</b></summary>

`modules/05-branding.sh` replaces the Fedora identity with Alyss. It reads
`VERSION_ID` and `SUPPORT_END` from the Fedora base image's original
`/usr/lib/os-release`, then writes:

- `/usr/lib/os-release` (and `/etc/os-release`, a symlink to it):
  `NAME="Alyss"`, `PRETTY_NAME="Alyss <version>"`, `ID=alyss`,
  `ID_LIKE="fedora"`, `VERSION_ID=<version>` and `LOGO=alyss-linux`. Keeping
  `ID_LIKE=fedora` lets Fedora tools, dnf and Mandara continue to detect the
  Fedora family.
- `/usr/lib/fedora-release`, `/usr/lib/alyss-release`, `/etc/system-release`,
  `/etc/alyss-release` and `/usr/lib/system-release-cpe` with the Alyss name.
- `/etc/issue` is a symlink to `/usr/lib/issue`, which uses `\S`; agetty
  expands it to `PRETTY_NAME`, so the console login banner shows
  `Alyss <version>`.

The boot menu title is generated by bootc/ostree from `PRETTY_NAME` in the
deployment's `/usr/lib/os-release` (plus the deployment version and index), so
new deployments show `Alyss <version>` in the boot loader. The UEFI firmware
entry created by bootupd uses the system-release identity as well.

The source images are in `src/branding/` (`Alyss.png`, `AlyssAlt.png`,
`AlyssDots.png`, `AlyssLinux.png`, `AlyssMinimal.png`). They are PNG images
with a transparent background, so they are never converted to JPEG. They are
scaled and centered with their transparency preserved into all icon sizes under
`/usr/share/icons/hicolor/<size>/apps/` as `alyss.png`, `alyss-alt.png`,
`alyss-dots.png`, `alyss-linux.png` and `alyss-minimal.png`, with 256 px copies
in `/usr/share/pixmaps/`. `distributor-logo.png` points to `alyss-linux.png`.
`LOGO=alyss-linux` in `/usr/lib/os-release` makes the desktop About page show
the Alyss Linux logo. The `Alyss Update` desktop entry uses the `alyss-alt`
icon, which comes from `AlyssAlt.png`.

`fastfetch` is installed with a system config (`/etc/fastfetch/config.jsonc`)
that uses the Alyss ASCII art from `Alyss.txt` (installed as
`/usr/share/alyss/fastfetch-logo.txt`) and the Mandara palette colors. Its OS
line reads `Alyss <version>` from `/etc/os-release`.

To move to Fedora 46, change the `FROM` tag in the `Containerfile` to
`quay.io/fedora/fedora-bootc:46`. The branding module reads `VERSION_ID` from
the new base, so `os-release`, release files, boot menu, console banner and
fastfetch all become `Alyss 46` with no other edits.

Internal Fedora package metadata (`rpm -q fedora-release-*`) still uses the
Fedora name for compatibility; it is not user-facing branding.

</details>

<details>
<summary><b>🪟 Niri and Mandara</b></summary>

Niri is installed from the **official Fedora repositories** (`niri` 26.04.x on
Fedora 45), not from a COPR and not from source. `xwayland-satellite` is
installed for XWayland support. The default configuration is in
`files/etc/niri/config.kdl` and starts `/usr/bin/mandara` with Niri.

For new users, `/etc/skel/.config/niri/config.kdl` includes the system config
and Mandara's generated drop-in (`~/.config/mandara/generated/niri.kdl`).
Users with an existing home can copy `/etc/niri/config.kdl` to
`~/.config/niri/config.kdl` or run `mandara setup --compositor niri --autostart`.

Mandara is installed system-wide from the official **prebuilt RPM** published in
the latest GitHub release (x86_64 and aarch64). On every build,
`modules/30-mandara.sh` asks GitHub for the latest release tag, downloads the
matching `mandara-<version>-1.<arch>.rpm` and the release's `SHA256SUMS` asset
over HTTPS, verifies the SHA-256 checksum and installs the RPM with dnf. The
daily 10:00 UTC build therefore installs a new Mandara release the day it is
published; no version is pinned in the repository.

Why the RPM instead of compiling from source:

- It is the project's official release artifact and includes all companions,
  desktop entries, icons, PAM file and language packs.
- No Rust toolchain or build dependencies are installed in the final image.

`mandara install` is not used: it is an interactive installer for traditional
desktop systems and installs into the user's home. In Alyss the binaries live in
`/usr/bin` (root-owned, part of the image), so `mandara greeter use` and greetd
run `/usr/bin/mandara` directly.

Login and session:

- **greetd** runs **Mandara Login** in `cage` as the system login manager
  (`/etc/greetd/config.toml`, user `greetd` from the Fedora package).
- Niri is the Wayland session (`/usr/share/wayland-sessions/niri.desktop`).
- Mandara Shell starts with Niri through `spawn-at-startup "/usr/bin/mandara"`.
- `mandara setup --compositor niri --autostart` runs at build time against
  `/etc/skel` to generate the default Mandara config and Niri drop-in for new
  users.

Required runtime packages used by Mandara are split between `modules/10-system.sh`
(services, keyring, fonts, audio, network, Bluetooth) and `modules/20-niri.sh`
(Vulkan/OpenGL, portals, Wayland stack). No build-only dependencies are present.

</details>

<details>
<summary><b>🧰 Kitty, Plymouth, keyrings and extra tools</b></summary>

- **Kitty**: `/etc/xdg/kitty/kitty.conf` is the default config for every user.
  It includes `/etc/xdg/kitty/themes/mandara.conf`, the Mandara Corniche color
  palette, so the terminal matches Mandara Shell.
- **Plymouth**: module 11 installs Plymouth with the Fedora spinner animation
  and the `alyss` theme. The watermark below the spinner is
  `src/branding/AlyssLinux.png`. `/etc/plymouth/plymouthd.conf` selects the
  theme, `/usr/lib/dracut/dracut.conf.d/90-alyss-plymouth.conf` adds Plymouth to
  the initramfs, and `/usr/lib/bootc/kargs.d/20-plymouth.toml` sets `rhgb` and
  `quiet`. The initramfs is built with the theme later in module 15.
- **Keyring and Seahorse**: module 18 installs `gnome-keyring`,
  `gnome-keyring-pam`, `libsecret` and `seahorse`. Skwir, the portals and other
  apps share the keyring, and Seahorse manages it as a system package.
- **Distrobox and DistroShelf**: module 13 installs `distrobox`, `podman` and
  `skopeo`. DistroShelf is preinstalled from Flathub on first boot and uses the
  host Distrobox and Podman tools.
- **Disk tools**: module 14 installs GParted, GNOME Disks and `lxpolkit` for
  every user. GNOME Disks is the only GNOME desktop app. The build fails if
  GDM, GNOME Shell or another GNOME desktop component is installed.

</details>

## 🏗️ Build and usage

```bash
just build                       # build the generic image as localhost/alyss:latest
just build alyss-nvidia latest nvidia  # build the NVIDIA image
just build-qcow2                 # build a QCOW2 VM image from the generic image
just build-iso                   # build the light network installer ISO
just lint                        # shellcheck all Bash scripts
just check                       # check Justfile syntax
```

`just build` takes the image name, tag and variant (`generic` or `nvidia`).
`generic` is the default. The workflow builds both images, pushes them under
their own names and signs both with the repository cosign key (`cosign.pub` and
the `SIGNING_SECRET` repository secret):

- `ghcr.io/<owner>/alyss`
- `ghcr.io/<owner>/alyss-nvidia`

GitHub Actions builds a network installer ISO for each image in
`build-iso.yml`: `Alyss-Installer-Generic.iso` for the generic image and
`Alyss-Installer-NVIDIA.iso` for the NVIDIA image. The workflow runs only when
`installer/**` or that workflow changes; it is not rebuilt on image builds.

Both installer ISOs use `image-builder-cli` (`ghcr.io/osbuild/image-builder-cli`)
with the `generic-iso` type and the installer container in
`installer/Containerfile`. The ISOs do not contain the Alyss image. Anaconda
runs `bootc --source-imgref registry:ghcr.io/<owner>/alyss:latest
--target-imgref ghcr.io/<owner>/alyss:latest` for the generic ISO, and the same
commands with `ghcr.io/<owner>/alyss-nvidia:latest` for the NVIDIA ISO. Each ISO
fetches the matching current image from GHCR at install time and the installed
system tracks that image for updates. The same ISOs can be used after the
images are updated. Rebuild them only when the installer files change. The
workflow runs on pushes and pull requests that change `installer/**` or
`.github/workflows/build-iso.yml`, and on manual dispatch. It uploads each ISO
and its SHA-256 sum as `alyss-installer-iso-generic` and
`alyss-installer-iso-nvidia`.

The NVIDIA modules themselves are signed with Universal Blue's Secure Boot key,
not a self-signed key. The build checks all five modules against that key and
stops if a signature does not match.

Switch a bootc system to a locally built image (the image must be in root's
containers storage, see the Justfile and README instructions in the recipes):

```bash
sudo bootc switch --transport containers-storage localhost/alyss:latest
```

---

<p align="center">
  <img src="src/branding/AlyssAlt.png" width="56" alt="Alyss Alt">
  <br>
  <sub>Built with 💜 for Niri, Mandara Shell and the bootc model.</sub>
</p>
