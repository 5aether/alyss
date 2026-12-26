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

# Universal Blue images with the signed OGC kernel and NVIDIA open driver.
# They are only published for x86_64.
FROM --platform=linux/amd64 ghcr.io/ublue-os/akmods-nvidia-open:ogc-45 AS akmods-ogc-nvidia
FROM --platform=linux/amd64 ghcr.io/ublue-os/akmods:ogc-45 AS akmods-ogc-common

# Universal Blue Homebrew files, setup service and update timers.
FROM --platform=linux/amd64 ghcr.io/ublue-os/brew:latest AS brew

# Minimal Fedora bootc base. Universal Blue retired its base-main image in
# December 2026, so Alyss uses the official minimal image. See the README.
FROM quay.io/fedora/fedora-bootc:45 AS build-base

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

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=bind,from=akmods-ogc-common,source=/kernel-rpms,target=/akmods-kernel-rpms \
    --mount=type=bind,from=akmods-ogc-common,source=/rpms/ublue-os,target=/akmods-addons \
    /ctx/modules/15-ogc-kernel.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/20-niri.sh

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

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/40-integrations.sh

# The Handbrake bridge binary is built from source in handbrake-builder.
COPY --from=handbrake-builder /handbrake /usr/bin/handbrake

# NVIDIA image: the OGC kernel plus the signed NVIDIA open driver. This image
# is published as alyss-nvidia.
FROM build-base AS nvidia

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

# Generic image: the OGC kernel without NVIDIA, for AMD, Intel and any other
# x86_64 hardware. It is the default target and is published as alyss.
FROM build-base AS generic

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    NVIDIA=0 /ctx/modules/16-nvidia.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/90-finalize.sh

# Check that the final image follows the bootc image model.
RUN bootc container lint
