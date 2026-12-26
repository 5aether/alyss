# Build context: module scripts and system files, not copied into the final image.
FROM scratch AS ctx
COPY modules /modules
COPY files /files

# Minimal Fedora bootc base. Universal Blue's base-main was retired in December 2026,
# so the minimal official Fedora bootc image is used (see README).
FROM quay.io/fedora/fedora-bootc:45

# Each module is one build layer with one responsibility.
# Change a module and only it and the later layers are rebuilt.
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
    /ctx/modules/20-niri.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/30-mandara.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/40-integrations.sh

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/modules/90-finalize.sh

# Verify the final image follows the bootc image model.
RUN bootc container lint
