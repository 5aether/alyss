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

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/40-integrations.sh

# The Handbrake bridge binary is built from source in handbrake-builder.
COPY --from=handbrake-builder /handbrake /usr/bin/handbrake

# Generic image: the OGC kernel without NVIDIA, for AMD, Intel and any other
# x86_64 hardware. It is the default target and is published as alyss. The
# NVIDIA image uses this image as its base.
FROM build-base AS generic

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
