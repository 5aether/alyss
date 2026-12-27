<p align="center">
  <img src="src/branding/AlyssLinux.png" width="520" alt="Alyss Linux">
</p>

<h1 align="center">Alyss</h1>

<p align="center">
  A clean purple Linux desktop built on <b>Niri</b> and <b>Mandara Shell</b>.<br>
  Gaming ready. Easy to update. Made for everyone.
</p>

<p align="center">
  <a href="https://github.com/5aether/alyss/releases/latest"><img src="https://img.shields.io/github/v/release/5aether/alyss?style=for-the-badge&color=8b5cf6&labelColor=1e1b4b&label=version" alt="Latest version"></a>
  <a href="https://github.com/5aether/alyss/stargazers"><img src="https://img.shields.io/github/stars/5aether/alyss?style=for-the-badge&color=a855f7&labelColor=1e1b4b&label=stars" alt="Stars"></a>
  <img src="https://img.shields.io/github/commit-activity/t/5aether/alyss?style=for-the-badge&color=7c3aed&labelColor=1e1b4b&label=commits" alt="Commits">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/5aether/alyss?style=for-the-badge&color=d946ef&labelColor=1e1b4b&label=license" alt="License"></a>
</p>

---

## Download

### Installer ISO

Download the ISO directly. No build needed.

| Edition | ISO | Checksum |
|:--|:--|:--|
| **Generic** (AMD, Intel and other x86_64) | **[Download Alyss-Installer-Generic.iso](https://github.com/5aether/alyss/releases/download/iso-generic/Alyss-Installer-Generic.iso)** | [SHA-256](https://github.com/5aether/alyss/releases/download/iso-generic/Alyss-Installer-Generic.iso.sha256) |
| **NVIDIA** (RTX 20/30/40/50, GTX 16) | **[Download Alyss-Installer-NVIDIA.iso](https://github.com/5aether/alyss/releases/download/iso-nvidia/Alyss-Installer-NVIDIA.iso)** | [SHA-256](https://github.com/5aether/alyss/releases/download/iso-nvidia/Alyss-Installer-NVIDIA.iso.sha256) |

The ISO is a small network installer. You need internet during the install.

Write it to a USB drive with **Fedora Media Writer**, or with:

```bash
sudo dd if=Alyss-Installer-Generic.iso of=/dev/sdX bs=4M status=progress oflag=sync
```

Check the device name with `lsblk` first. `/dev/sdX` is only an example.

### Rebase an existing system

Already using Fedora Silverblue, Kinoite, Bazzite, Bluefin, Aurora or Alyss?
You can switch to Alyss with one command. Your home folder stays.

**Generic image** (AMD, Intel and other x86_64):

```bash
sudo bootc switch ghcr.io/5aether/alyss:latest
sudo systemctl reboot
```

**NVIDIA image** (RTX 20/30/40/50, GTX 16):

```bash
sudo bootc switch ghcr.io/5aether/alyss-nvidia:latest
sudo systemctl reboot
```

If you do not like it, go back with `sudo bootc rollback`.

---

## What you get

- **Desktop** · Niri, Mandara Shell, Kitty, Fastfetch and a purple Alyss boot splash.
- **Apps** · Bazaar app store, Flatseal, DistroShelf, Skwir file manager, GParted and GNOME Disks.
- **Gaming** · Native Steam, GameMode, MangoHud and Gamescope. `ujust` setups for Content Manager, No Hesi, Handbrake and Deadband.
- **Performance** · Signed OGC kernel, signed NVIDIA open driver in the NVIDIA image, full codecs and GPU firmware.
- **Updates** · A tray icon tells you when a new Alyss version is ready. Alyss Update updates the system, Flatpak apps and Homebrew in one step.

---

## Updates

A new Alyss image is built every day. Versions look like **45.31** or **45.32**:
the first number is the Fedora version, the second number goes up with every build.
When Fedora 46 comes out, the version becomes **46.1**, **46.2** and so on.

The **Alyss Update** tray icon stays in the background. It shows the Alyss Alt
logo in the tray and sends a notification when a new version is on GitHub.

Click the icon for the menu:

1. **Open Updater** — start Alyss Update.
2. **Check for Updates** — check GitHub right now.
3. **Quit** — close the tray icon and stop the updater service.

You can also update from a terminal:

```bash
alyss-update          # menu: system image, Flatpak apps and Homebrew
sudo bootc upgrade    # system image only
```

Reboot after a system image update. The tray runs as a user service:
`systemctl --user status alyss-update-tray`.

---

## Credits

Alyss is built on the work of these projects. Thank you.

| | Project | What it gives Alyss |
|:--:|:--|:--|
| 🌌 | [**Niri**](https://github.com/YaLTeR/niri) | The Wayland desktop compositor |
| 🐚 | [**Mandara Shell**](https://github.com/theHamdiz/mandara) | The shell, panel, login screen and notifications |
| 🎩 | [**Fedora**](https://fedoraproject.org/) | The base system and package sources |
| 💙 | [**Universal Blue**](https://universal.blue/) | The OGC kernel, NVIDIA open driver and Homebrew base |
| ⚡ | [**RPM Fusion**](https://rpmfusion.org/) | Full codecs and Steam packages |
| 📦 | [**Flathub**](https://flathub.org/) | The app store and Flatpak apps |
| 🗂️ | [**Skwir**](https://skwir.org/) | The file manager |
| 🐳 | [**Distrobox**](https://github.com/89luca89/distrobox) & [**Podman**](https://podman.io/) | Containers for other Linux distributions |
| 🍺 | [**Homebrew**](https://brew.sh/) | Command line apps |
| 🐱 | [**Kitty**](https://sw.kovidgoyal.net/kitty/) | The terminal |
| ⚡ | [**Fastfetch**](https://github.com/fastfetch-cli/fastfetch) | System information in the terminal |
| 🎨 | [**Plymouth**](https://www.freedesktop.org/wiki/Software/Plymouth/) | The boot splash |

---

<p align="center">
  <sub>Licensed under the <a href="LICENSE">Apache License 2.0</a> · Made with 💜</sub>
</p>
