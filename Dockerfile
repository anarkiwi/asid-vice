# asid-vice headless image.
#
# Multi-stage build. The "builder" stage compiles VICE with --enable-headlessui
# (no GTK/SDL window) and installs x64sc plus the C64
# ROMs into /opt/vice. The "runtime" stage is a slim Debian image with only
# the runtime libraries x64sc actually needs, plus that /opt/vice tree.
#
# The container's entrypoint starts x64sc with the binary monitor listening on TCP
# 6502 (bound to 0.0.0.0 so connections from outside the container work).
# An external application can then connect and drive the emulator using the
# `keymatrix` (input) and `screenscrape` (output) commands documented in
# README.md.
#
# Build:
#   docker build -t asid-vice .
#
# Run (default: just listen on binmon):
#   docker run --rm -p 6502:6502 asid-vice
#
# Run with a disk image autostarted:
#   docker run --rm -p 6502:6502 \
#       -v "$PWD/Commando.d64:/work/disk.d64:ro" \
#       asid-vice -autostart /work/disk.d64
#
# The PRG/D64 path is appended to the default arguments, so any extra args you pass
# to `docker run` are passed straight to x64sc.

# ---------------------------------------------------------------------------
# Stage 1: build
# ---------------------------------------------------------------------------
FROM debian:bookworm-slim AS builder

ENV DEBIAN_FRONTEND=noninteractive

# Build deps. SDL/GLEW/GTK are *not* needed for --enable-headlessui, but
# we keep libpng (for screenshot subsystem) and libasound (for the audio
# pipeline; harmless even when no device is attached). `file` is required by
# src/Makefile.am's infocontrib.h rule (`file --mime-encoding`); the slim base
# image does not ship it, unlike the Ubuntu CI runner that runs build.sh.
RUN apt-get update && apt-get install -y --no-install-recommends \
        autoconf \
        automake \
        build-essential \
        byacc \
        ca-certificates \
        dos2unix \
        file \
        flex \
        git \
        libasound2-dev \
        libcurl4-openssl-dev \
        libevdev-dev \
        libglib2.0-dev \
        libpng-dev \
        libpulse-dev \
        pkg-config \
        texinfo \
        xa65 \
        zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /src
COPY upstream/vice/ upstream/vice/
COPY tools/ tools/
COPY src/revice/ src/revice/
RUN tools/prepare-vice.sh
WORKDIR /src/.cache/vice

# `--prefix=/opt/vice` so the runtime stage can copy a single self-contained
# tree. Headless UI, no docs, no real-device (OpenCBM), no SDL/GTK.
# VICE links linenoise-ng from src/lib without an x64sc dependency.
# Build recursive targets shared by several x64sc prerequisites once to avoid
# concurrent sub-makes writing the same archives.
RUN ./autogen.sh \
    && ./configure \
        --disable-arch \
        --prefix=/opt/vice \
        --enable-headlessui \
        --with-alsa \
        --disable-html-docs \
        --disable-realdevice \
        --disable-rs232 \
    && export MAKEFLAGS="-j$(nproc)" \
    && make -C src/arch/shared \
    && make -C src/core \
    && make -C src/lib \
    && make -C src/c64/cart \
    && make -C src x64sc-program \
    && install -Ds src/x64sc /opt/vice/bin/x64sc \
    && make -C data install

# ---------------------------------------------------------------------------
# Stage 2: runtime
# ---------------------------------------------------------------------------
FROM debian:bookworm-slim AS runtime

ENV DEBIAN_FRONTEND=noninteractive

# Just the shared libs x64sc actually links to (`ldd` of the headless binary).
RUN apt-get update && apt-get install -y --no-install-recommends \
        libasound2 \
        libcurl4 \
        libpng16-16 \
        libpulse0 \
        zlib1g \
    && rm -rf /var/lib/apt/lists/*

# Copy the installed VICE tree (binary + ROMs + data) from the builder.
COPY --from=builder /opt/vice /opt/vice

ENV PATH=/opt/vice/bin:$PATH

# VICE expects ~/.config/vice and ~/.local/state/vice to exist; without them
# the headless build segfaults trying to write its log file. Pre-create.
RUN mkdir -p /root/.config/vice /root/.local/state/vice /root/.cache/vice

# Working directory for mounting disk/prg/snapshot images.
WORKDIR /work

# Binary monitor port. Use `-p 6502:6502` on `docker run` to expose it.
EXPOSE 6502

# Default invocation: headless x64sc with the binary monitor bound to
# 0.0.0.0 so external clients can connect. Any additional `docker run`
# arguments are appended (e.g. `-autostart /work/foo.d64`).
ENTRYPOINT ["x64sc", \
    "-default", \
    "-warp", \
    "-binarymonitor", \
    "-binarymonitoraddress", "ip4://0.0.0.0:6502", \
    "-sounddev", "dummy", \
    "-silent" \
]
