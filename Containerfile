# Build files for the image build. They are not copied into the final image.
FROM scratch AS ctx
COPY modules /modules
COPY files /files
COPY src /src

# Build the Handbrake bridge in a throwaway stage. The final image only gets
# the compiled binary and needs the libusb runtime.
FROM quay.io/fedora/fedora-bootc:45 AS handbrake-builder
COPY --from=ctx /src/handbrake /build
RUN dnf5 install -y --setopt=install_weak_deps=False gcc libusb1-devel && \
    gcc -O2 -Wall -Wextra -Werror -o /handbrake /build/handbrake.c -lusb-1.0

# Download the Alyss Updater GUI binary. The alyss-updater repository builds
# and publishes it with GitHub Actions on every commit:
# https://github.com/5aether/alyss-updater/releases/latest
FROM quay.io/fedora/fedora-bootc:45 AS updater-download
ARG UPDATER_URL=https://github.com/5aether/alyss-updater/releases/latest/download/alyss-updater-x86_64
RUN dnf5 install -y --setopt=install_weak_deps=False curl-minimal && \
    curl -fsSL --retry 3 -o /alyss-updater "${UPDATER_URL}" && \
    chmod 0755 /alyss-updater

# Download the Alyss Utilities GUI binary. The alyss-utilities repository builds
# and publishes it with GitHub Actions on every commit:
# https://github.com/5aether/alyss-utilities/releases/latest
FROM quay.io/fedora/fedora-bootc:45 AS utilities-download
ARG UTILITIES_URL=https://github.com/5aether/alyss-utilities/releases/latest/download/alyss-utilities-x86_64
RUN dnf5 install -y --setopt=install_weak_deps=False curl-minimal && \
    curl -fsSL --retry 3 -o /alyss-utilities "${UTILITIES_URL}" && \
    chmod 0755 /alyss-utilities

# Shell tools downloaded from upstream and pinned by checksum. Every package is
# fetched in its own stage, so the final image gets one layer per package.
FROM quay.io/fedora/fedora-bootc:45 AS download-tools
RUN dnf5 install -y --setopt=install_weak_deps=False curl-minimal tar gzip

# Antidote v2.4.0, the plugin manager used to assemble the Zsh loader.
FROM download-tools AS antidote-src
RUN curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o /tmp/antidote.tar.gz \
        https://github.com/mattmc3/antidote/archive/refs/tags/v2.4.0.tar.gz && \
    printf '%s  %s\n' c35f87c063211ffb4b39de4f152b7846e3df6335aa8f4fe6edd19ea0dae3046b /tmp/antidote.tar.gz | sha256sum -c - && \
    mkdir -p /antidote && \
    tar -xzf /tmp/antidote.tar.gz -C /antidote --strip-components=1 && \
    rm -f /tmp/antidote.tar.gz

# Zsh plugins bundled offline. Each repository is pinned by commit and checksum.
FROM download-tools AS plugin-fzf-tab
RUN curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o /tmp/plugin.tar.gz \
        https://github.com/Aloxaf/fzf-tab/archive/62e540188b0e9ef2c98f4f9fa228fb0fb24a55d0.tar.gz && \
    printf '%s  %s\n' 9f6b2ce51501e7f832d29a4ca6918fe3a597932a36277f71d37c9d0db996d6e0 /tmp/plugin.tar.gz | sha256sum -c - && \
    mkdir -p /plugin && \
    tar -xzf /tmp/plugin.tar.gz -C /plugin --strip-components=1 && \
    rm -f /tmp/plugin.tar.gz

FROM download-tools AS plugin-zsh-autosuggestions
RUN curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o /tmp/plugin.tar.gz \
        https://github.com/zsh-users/zsh-autosuggestions/archive/85919cd1ffa7d2d5412f6d3fe437ebdbeeec4fc5.tar.gz && \
    printf '%s  %s\n' 20665e469e720e674964a66854d5534b9af78cdfd438512746ecd1ade8e819ce /tmp/plugin.tar.gz | sha256sum -c - && \
    mkdir -p /plugin && \
    tar -xzf /tmp/plugin.tar.gz -C /plugin --strip-components=1 && \
    rm -f /tmp/plugin.tar.gz

FROM download-tools AS plugin-zsh-history-substring-search
RUN curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o /tmp/plugin.tar.gz \
        https://github.com/zsh-users/zsh-history-substring-search/archive/a0bdb0d47dbaba31dba2db7af8c48a5d9c74049a.tar.gz && \
    printf '%s  %s\n' b9edc11a4a04d2a5cc23bb7bafd8f02935240a45efe8a2fa61605b7636ecb22f /tmp/plugin.tar.gz | sha256sum -c - && \
    mkdir -p /plugin && \
    tar -xzf /tmp/plugin.tar.gz -C /plugin --strip-components=1 && \
    rm -f /tmp/plugin.tar.gz

FROM download-tools AS plugin-zsh-autopair
RUN curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o /tmp/plugin.tar.gz \
        https://github.com/hlissner/zsh-autopair/archive/449a7c3d095bc8f3d78cf37b9549f8bb4c383f3d.tar.gz && \
    printf '%s  %s\n' e7405cb0fb1ebb7996cb474ae82d2b596c3a150527bb0694237d8e433e57e15c /tmp/plugin.tar.gz | sha256sum -c - && \
    mkdir -p /plugin && \
    tar -xzf /tmp/plugin.tar.gz -C /plugin --strip-components=1 && \
    rm -f /tmp/plugin.tar.gz

FROM download-tools AS plugin-zsh-you-should-use
RUN curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o /tmp/plugin.tar.gz \
        https://github.com/MichaelAquilina/zsh-you-should-use/archive/5f3d129864ee4505043d88c3486224f1d75b692e.tar.gz && \
    printf '%s  %s\n' 273907a3529525834b434071d3d761479ff393b1869fbd41c971cf2cd620b65e /tmp/plugin.tar.gz | sha256sum -c - && \
    mkdir -p /plugin && \
    tar -xzf /tmp/plugin.tar.gz -C /plugin --strip-components=1 && \
    rm -f /tmp/plugin.tar.gz

FROM download-tools AS plugin-zsh-syntax-highlighting
RUN curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o /tmp/plugin.tar.gz \
        https://github.com/zsh-users/zsh-syntax-highlighting/archive/85d8df2429db0a1eba933f2d4d1f06ed4782f2ae.tar.gz && \
    printf '%s  %s\n' f64a54bf41eb704bfab0096fb9b8bced6087c03708ff1a1dabd051f14df3c9a3 /tmp/plugin.tar.gz | sha256sum -c - && \
    mkdir -p /plugin && \
    tar -xzf /tmp/plugin.tar.gz -C /plugin --strip-components=1 && \
    rm -f /tmp/plugin.tar.gz

FROM download-tools AS plugin-zsh-completions
RUN curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o /tmp/plugin.tar.gz \
        https://github.com/zsh-users/zsh-completions/archive/5ba9d709dc8995a18e9c9e7278558e550c833496.tar.gz && \
    printf '%s  %s\n' 280ea98fa845b09bda07f299ee9642a45acde0227a63e0ed968cc7914100e71f /tmp/plugin.tar.gz | sha256sum -c - && \
    mkdir -p /plugin && \
    tar -xzf /tmp/plugin.tar.gz -C /plugin --strip-components=1 && \
    rm -f /tmp/plugin.tar.gz

# Starship v1.28.1, the cross-shell prompt (static binary).
FROM download-tools AS starship-download
RUN curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o /tmp/starship.tar.gz \
        https://github.com/starship/starship/releases/download/v1.28.1/starship-x86_64-unknown-linux-musl.tar.gz && \
    printf '%s  %s\n' e37c84a07c3ed34da273934c2474380ddac1f1c67a6593051e8a938b04e3e168 /tmp/starship.tar.gz | sha256sum -c - && \
    mkdir -p /starship-dir && \
    tar -xzf /tmp/starship.tar.gz -C /starship-dir && \
    install -Dm0755 /starship-dir/starship /starship && \
    rm -rf /tmp/starship.tar.gz /starship-dir

# Geist Mono Regular, the terminal font, from the Nerd Fonts release so it
# includes the Nerd Font icon glyphs.
FROM quay.io/fedora/fedora-bootc:45 AS geist-mono-download
RUN dnf5 install -y --setopt=install_weak_deps=False curl-minimal unzip && \
    curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o /tmp/geist.zip \
        https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/GeistMono.zip && \
    printf '%s  %s\n' 4799a6c340f3993cea7f59c256c723afb3e70233471ea9042d92f153b87ef83e /tmp/geist.zip | sha256sum -c - && \
    mkdir -p /geist-mono /geist-license && \
    unzip -j /tmp/geist.zip GeistMonoNerdFont-Regular.otf -d /geist-mono && \
    unzip -j /tmp/geist.zip LICENSE -d /geist-license && \
    rm -f /tmp/geist.zip

# Universal Blue images with the signed OGC kernel and NVIDIA open driver.
# They are only published for x86_64.
FROM --platform=linux/amd64 ghcr.io/ublue-os/akmods-nvidia-open:ogc-45 AS akmods-ogc-nvidia
FROM --platform=linux/amd64 ghcr.io/ublue-os/akmods:ogc-45 AS akmods-ogc-common

# Marker package for gparted: Mandara Shell has its own polkit agent.
FROM quay.io/fedora/fedora-bootc:45 AS polkit-provider
COPY --from=ctx /src/polkit-agent.spec /tmp/polkit-agent.spec
RUN dnf5 install -y --setopt=install_weak_deps=False rpm-build && \
    mkdir -p /rpmbuild/BUILD /rpmbuild/RPMS /rpmbuild/SOURCES /rpmbuild/SPECS /rpmbuild/SRPMS && \
    rpmbuild -bb --define "_topdir /rpmbuild" /tmp/polkit-agent.spec && \
    cp /rpmbuild/RPMS/noarch/*.rpm /alyss-polkit-agent.rpm

# Universal Blue Homebrew files and setup service.
FROM --platform=linux/amd64 ghcr.io/ublue-os/brew:latest AS brew

# Clean Fedora repository files for the NVIDIA stage. The generic image removes
# all repositories in module 90, but the NVIDIA stage installs packages after
# that. Collect the base repository files in one known directory.
FROM quay.io/fedora/fedora-bootc:45 AS fedora-repos
RUN mkdir -p /repos && \
    for dir in /usr/share/dnf5/repos.d /etc/yum.repos.d; do \
        if [ -d "${dir}" ]; then cp -aL "${dir}/." /repos/; fi; \
    done

# Minimal Fedora bootc base. Universal Blue retired its base-main image in
# December 2026, so Alyss uses the official minimal image. See the README.
FROM quay.io/fedora/fedora-bootc:45 AS build-base

# Alyss version (Fedora major.build number), set by the build workflow.
ARG ALYSS_VERSION=""
# Daily cache bust. Its value changes once per day in CI.
ARG CACHEBUST=""

# Each module is one build step. If you change a module, that step and the
# steps after it are rebuilt.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/05-branding.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/10-system.sh

# Plymouth boot splash with the AlyssLinux logo.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/11-plymouth.sh

# RPM Fusion, full ffmpeg, GStreamer plugins and all other codecs.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/12-codecs.sh

# Distrobox and Podman.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/13-distrobox.sh

# GParted and GNOME Disks.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=bind,from=polkit-provider,source=/alyss-polkit-agent.rpm,target=/tmp/alyss-polkit-agent.rpm \
    /ctx/modules/14-disk-tools.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=bind,from=akmods-ogc-common,source=/kernel-rpms,target=/akmods-kernel-rpms \
    --mount=type=bind,from=akmods-ogc-common,source=/rpms/ublue-os,target=/akmods-addons \
    /ctx/modules/15-ogc-kernel.sh

# GNOME Keyring and Seahorse.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/18-keyrings.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/20-niri.sh

# Display brightness: brightnessctl for panels and ddcutil for DDC/CI monitors.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/21-brightness.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/22-gaming.sh

# Zsh as the default user shell and its command-line tools.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/23-zsh.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/25-skwir.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/30-mandara.sh

# Homebrew files and services from Universal Blue.
COPY --from=brew /system_files /

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/35-homebrew.sh

# The Alyss Updater GUI binary, downloaded from the alyss-updater release.
COPY --from=updater-download /alyss-updater /usr/bin/alyss-updater
# The Alyss Utilities GUI binary, downloaded from the alyss-utilities release.
COPY --from=utilities-download /alyss-utilities /usr/bin/alyss-utilities
# Starship, Antidote and the Zsh plugins, one layer per package.
COPY --from=starship-download /starship /usr/bin/starship
# GeistMono Nerd Font Regular for the terminal, in its own layer with its
# license.
COPY --from=geist-mono-download /geist-mono/GeistMonoNerdFont-Regular.otf /usr/share/fonts/geist-mono-nerd/GeistMonoNerdFont-Regular.otf
COPY --from=geist-mono-download /geist-license/LICENSE /usr/share/licenses/geist-mono-nerd/LICENSE
COPY --from=antidote-src /antidote /usr/share/alyss/zsh/antidote
COPY --from=plugin-fzf-tab /plugin /usr/share/alyss/zsh/plugins/fzf-tab
COPY --from=plugin-zsh-autosuggestions /plugin /usr/share/alyss/zsh/plugins/zsh-autosuggestions
COPY --from=plugin-zsh-history-substring-search /plugin /usr/share/alyss/zsh/plugins/zsh-history-substring-search
COPY --from=plugin-zsh-autopair /plugin /usr/share/alyss/zsh/plugins/zsh-autopair
COPY --from=plugin-zsh-you-should-use /plugin /usr/share/alyss/zsh/plugins/zsh-you-should-use
COPY --from=plugin-zsh-syntax-highlighting /plugin /usr/share/alyss/zsh/plugins/zsh-syntax-highlighting
COPY --from=plugin-zsh-completions /plugin /usr/share/alyss/zsh/plugins/zsh-completions

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/40-integrations.sh

# The Handbrake bridge binary is built from source in handbrake-builder.
COPY --from=handbrake-builder /handbrake /usr/bin/handbrake

# Build the static Antidote plugin loader and check the shell integration.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/41-shell.sh

# Generic image: the OGC kernel without NVIDIA, for AMD, Intel and any other
# x86_64 hardware. It is the default target and is published as alyss. The
# NVIDIA image uses this image as its base.
FROM build-base AS generic

ARG CACHEBUST=""

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    NVIDIA=0 /ctx/modules/16-nvidia.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/90-finalize.sh

# Check that the final image follows the bootc image model.
RUN bootc container lint

# NVIDIA image: the generic image plus the signed NVIDIA open driver and its
# signed kernel modules. This image is published as alyss-nvidia. Every other
# package comes from the generic image.
FROM generic AS nvidia

ARG CACHEBUST=""

# The generic image has no repositories. Restore clean Fedora repository files
# for the NVIDIA package install; module 90 removes them again.
COPY --from=fedora-repos /repos/ /usr/share/dnf5/repos.d/
# dnf5 config-manager, used by nvidia-install.sh, needs this directory.
RUN install -d -m 0755 /etc/dnf/repos.override.d

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=bind,from=akmods-ogc-nvidia,source=/rpms,target=/akmods-rpms \
    NVIDIA=1 /ctx/modules/16-nvidia.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/90-finalize.sh

# Check that the final image follows the bootc image model.
RUN bootc container lint
