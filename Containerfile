# Build files for the image build. They are not copied into the final image.
FROM scratch AS ctx
COPY modules /modules
COPY files /files

# Universal Blue images with the signed OGC kernel and NVIDIA open driver.
# They are only published for x86_64.
FROM --platform=linux/amd64 ghcr.io/ublue-os/akmods-nvidia-open:ogc-45 AS akmods-ogc-nvidia
FROM --platform=linux/amd64 ghcr.io/ublue-os/akmods:ogc-45 AS akmods-ogc-common

# Universal Blue Homebrew files, setup service and update timers.
FROM --platform=linux/amd64 ghcr.io/ublue-os/brew:latest AS brew

# Minimal Fedora bootc base. Universal Blue retired its base-main image in
# December 2026, so Alyss uses the official minimal image. See the README.
FROM quay.io/fedora/fedora-bootc:45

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
    --mount=type=bind,from=akmods-ogc-nvidia,source=/rpms,target=/akmods-rpms \
    --mount=type=bind,from=akmods-ogc-nvidia,source=/kernel-rpms,target=/akmods-kernel-rpms \
    --mount=type=bind,from=akmods-ogc-common,source=/rpms/ublue-os,target=/akmods-addons \
    /ctx/modules/15-ogc-kernel-nvidia.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/20-niri.sh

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

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/90-finalize.sh

# Check that the final image follows the bootc image model.
RUN bootc container lint
