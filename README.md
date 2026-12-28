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
| **Generic** (AMD, Intel and other x86_64) | **[Download Alyss-Installer-Generic.iso](https://github.com/5aether/alyss/releases/latest/download/Alyss-Installer-Generic.iso)** | [SHA-256](https://github.com/5aether/alyss/releases/latest/download/Alyss-Installer-Generic.iso.sha256) |
| **NVIDIA** (RTX 20/30/40/50, GTX 16) | **[Download Alyss-Installer-NVIDIA.iso](https://github.com/5aether/alyss/releases/latest/download/Alyss-Installer-NVIDIA.iso)** | [SHA-256](https://github.com/5aether/alyss/releases/latest/download/Alyss-Installer-NVIDIA.iso.sha256) |

The ISO is a small network installer. It installs the **stable** version of Alyss. You need internet during the install.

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
sudo bootc switch ghcr.io/5aether/alyss:stable
sudo systemctl reboot
```

**NVIDIA image** (RTX 20/30/40/50, GTX 16):

```bash
sudo bootc switch ghcr.io/5aether/alyss-nvidia:stable
sudo systemctl reboot
```

The installer ISO and the releases use the **stable** version.

If you do not like it, go back with `sudo bootc rollback`.

### Switch to unstable

To use the newest builds instead of stable, rebase the system to the unstable
version:

**Generic image:**

```bash
sudo bootc switch ghcr.io/5aether/alyss:unstable
sudo systemctl reboot
```

**NVIDIA image:**

```bash
sudo bootc switch ghcr.io/5aether/alyss-nvidia:unstable
sudo systemctl reboot
```

To go back to stable, run the stable switch command again.

---

## What you get

- **Desktop** · Niri with Mandara Shell
- **Gaming** · Native Steam, GameMode, MangoHud and Gamescope. `ujust` setups for Content Manager, No Hesi, Handbrake and Deadband.
- **Performance** · Signed OGC kernel, signed NVIDIA open driver in the NVIDIA image, full codecs and GPU firmware.

---

## Updates

**Alyss Updater** is the graphical updater. Open it from the app menu or run:

```bash
alyss-updater
```

It updates the system image, Flatpak apps, Homebrew and Distrobox containers. In its settings you can enable or disable automatic updates and automatic update checks, and switch between the stable and unstable version of Alyss.

You can also update from a terminal:

```bash
alyss-update          # menu: system image, Flatpak apps, Homebrew and Distrobox containers
sudo bootc upgrade    # system image only
```

---

## Credits

Alyss is built on the work of these projects. Thank you.

| | Project | What it gives Alyss |
|:--:|:--|:--|
| 🌌 | [**Niri**](https://niri-wm.github.io/niri/) | The Wayland desktop compositor |
| 🐚 | [**Mandara Shell**](https://mandara.sh/) | The shell, panel, login screen and notifications |
| 🎩 | [**Fedora**](https://fedoraproject.org/) | The base system and package sources |
| 💙 | [**Universal Blue**](https://universal-blue.org/) | The OGC kernel, NVIDIA open driver and Homebrew base |
| 🗂️ | [**Skwir**](https://skwir.org/) | The file manager |

---

<p align="center">
  <sub>Licensed under the <a href="LICENSE">Apache License 2.0</a> · Made with 💜</sub>
</p>
