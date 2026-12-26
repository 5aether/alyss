# Alyss

A small, opinionated Fedora bootc image for a Wayland desktop built around
[Niri](https://github.com/niri-wm/niri) and
[Mandara Shell](https://github.com/theHamdiz/mandara).

## Base image

**Base:** `quay.io/fedora/fedora-bootc:45` (Fedora 45, minimal bootc image).

Why this base:

- Universal Blue's minimal image (`ghcr.io/ublue-os/base-main`) was retired on
  14 December 2026. Universal Blue no longer publishes a base image without a
  desktop; its remaining `*-main` images are Silverblue (GNOME) and Kinoite
  (KDE), and its end-user images (Bazzite, Bluefin, Aurora) include full desktops.
- The minimal official Fedora bootc image is the fallback required by the
  project priorities. It is actively maintained, signed and built for bootc.
- It avoids GNOME, KDE, compositors and applications that are not needed.

What is already included in the base:

- systemd, bootc, dnf5, rpm-ostree tooling, NetworkManager, polkit, sudo,
  a kernel and the Fedora base userspace (about 680 packages).
- No display manager, compositor, desktop environment, PipeWire or portals.

Trade-offs compared with other options:

- No RPM Fusion and no automatic update service from Universal Blue (Fedora
  bootc includes `bootc-fetch-apply-updates.timer` for automatic image updates;
  rollback is handled by bootc as usual).
- `rpm-ostree` and `dnf5` are available at build time; runtime package layering
  is not the intended way to customise the image.
- Ubuntu/custom mainline kernels, uBlue codecs and uBlue `ujust` recipes are not
  present. Add only what the image needs.

## Repository layout

```
Containerfile                  Modular image build (one RUN layer per module)
image.env                      Image name, description and build defaults
modules/                       Build modules, each with one responsibility
  05-branding.sh               Alyss identity, version derived from the Fedora base
  10-system.sh                 Audio, network, Bluetooth, power, keyring, fonts, fastfetch
  20-niri.sh                   Niri, Wayland stack, portals, terminal and tools
  30-mandara.sh                Verified, version-pinned Mandara release RPM
  40-integrations.sh           System files, login manager, services, user defaults
  90-finalize.sh               Package manager cleanup
files/                         Files copied into the image root (/)
  etc/niri/config.kdl          Default Niri configuration
  etc/skel/.config/niri/       Per-user Niri config that includes Mandara's drop-in
  etc/greetd/config.toml       greetd runs Mandara Login (in cage)
  etc/mandara/greeter.toml     Mandara Login defaults
  etc/fastfetch/config.jsonc   fastfetch config with the Alyss logo
  etc/systemd/system/greetd.service.d/50-mandara-console.conf
  usr/lib/tmpfiles.d/mandara.conf
  usr/share/alyss/fastfetch-logo.txt
disk/                          bootc-image-builder disk and ISO configs
Justfile                       Local build, rechunk, VM/ISO and lint recipes
.github/workflows/             Image and disk image builds
```

### How the modules are organised

Each `modules/NN-*.sh` script runs in its own `RUN` step in the Containerfile
with a bind-mounted build context. A module only touches its own concern:

- **10-system**: packages shared by every session.
- **20-niri**: the compositor and its Wayland/portal dependencies.
- **30-mandara**: the Mandara Shell release. To update Mandara, change
  `MANDARA_VERSION` and the `MANDARA_SHA256` sums in this file only.
- **40-integrations**: declarative files, login manager, services and the
  per-user defaults generated with `mandara setup`.
- **90-finalize**: removes package manager caches and logs.

Optional packages can be added as a new module (for example
`modules/50-optional.sh`) without touching the other modules.

The layers are build cache and image layers, not independently updated
components. bootc updates and rollbacks replace the whole image. Splitting the
build into modules makes changes rebuild fewer layers and keeps each package set
easy to inspect; it does not make OCI layers separately updatable. Use
`just rechunk` (chunkah) to split the published image into smaller layers for
better resumability, as in the build workflow.

## Branding and version

`modules/05-branding.sh` replaces the Fedora identity with Alyss. It reads
`VERSION_ID` and `SUPPORT_END` from the Fedora base image's original
`/usr/lib/os-release`, then writes:

- `/usr/lib/os-release` (and `/etc/os-release`, a symlink to it):
  `NAME="Alyss"`, `PRETTY_NAME="Alyss <version>"`, `ID=alyss`,
  `ID_LIKE="fedora"`, `VERSION_ID=<version>`. Keeping `ID_LIKE=fedora` lets
  Fedora tools, dnf and Mandara continue to detect the Fedora family.
- `/usr/lib/fedora-release`, `/usr/lib/alyss-release`, `/etc/system-release`,
  `/etc/alyss-release` and `/usr/lib/system-release-cpe` with the Alyss name.
- `/etc/issue` is a symlink to `/usr/lib/issue`, which uses `\S`; agetty
  expands it to `PRETTY_NAME`, so the console login banner shows
  `Alyss <version>`.

The boot menu title is generated by bootc/ostree from `PRETTY_NAME` in the
deployment's `/usr/lib/os-release` (plus the deployment version and index), so
new deployments show `Alyss <version>` in the boot loader. The UEFI firmware
entry created by bootupd uses the system-release identity as well.

`fastfetch` is installed with a system config (`/etc/fastfetch/config.jsonc`)
that uses the Alyss ASCII logo. Its OS line reads `Alyss <version>` from
`/etc/os-release`.

To move to Fedora 46, change the `FROM` tag in the `Containerfile` to
`quay.io/fedora/fedora-bootc:46`. The branding module reads `VERSION_ID` from
the new base, so `os-release`, release files, boot menu, console banner and
fastfetch all become `Alyss 46` with no other edits.

Internal Fedora package metadata (`rpm -q fedora-release-*`), Fedora package
repositories and the Fedora installer ISO volume label still use the Fedora
name for compatibility; they are not user-facing branding.

## Niri

Niri is installed from the **official Fedora repositories** (`niri` 26.04.x on
Fedora 45), not from a COPR and not from source. `xwayland-satellite` is
installed for XWayland support. The default configuration is in
`files/etc/niri/config.kdl` and starts `/usr/bin/mandara` with Niri.

For new users, `/etc/skel/.config/niri/config.kdl` includes the system config
and Mandara's generated drop-in (`~/.config/mandara/generated/niri.kdl`).
Users with an existing home can copy `/etc/niri/config.kdl` to
`~/.config/niri/config.kdl` or run `mandara setup --compositor niri --autostart`.

## Mandara

Mandara is installed system-wide from the official **prebuilt RPM** published in
the GitHub release `v0.65.0` (x86_64 and aarch64). The build script pins the
version and both SHA-256 sums from the release's `SHA256SUMS` asset, downloads
over HTTPS and verifies the checksum before installing with dnf.

Why the RPM instead of compiling from source:

- It is the project's official release artifact and includes all companions,
  desktop entries, icons, PAM file and language packs.
- No Rust toolchain or build dependencies are installed in the final image.
- Updates are a one-line version and checksum bump in `modules/30-mandara.sh`.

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

## Build and usage

```bash
just build                       # build localhost/alyss:latest with podman
just build-qcow2                 # build a QCOW2 VM image with bootc-image-builder
just build-iso                   # build an installer ISO
just lint                        # shellcheck all Bash scripts
just check                       # check Justfile syntax
```

Switch a bootc system to a locally built image (the image must be in root's
containers storage, see the Justfile and README instructions in the recipes):

```bash
sudo bootc switch --transport containers-storage localhost/alyss:latest
```

GitHub Actions builds and pushes `ghcr.io/<owner>/alyss` and (`build-disk.yml`)
the qcow2/anaconda ISO images. Image signing uses the cosign key configured in
the repository (`cosign.pub` and the `SIGNING_SECRET` repository secret).
