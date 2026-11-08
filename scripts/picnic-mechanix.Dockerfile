# picnic-mechanix.sh's cross image: the cross-rs base plus the arm64 dev packages that
# mechanix-comp and mechanix-launcher link against.
FROM ghcr.io/cross-rs/aarch64-unknown-linux-gnu:main

# libc6:arm64 pinned to the amd64 candidate: multiarch needs identical versions across mirrors.
RUN dpkg --add-architecture arm64 \
 && apt-get update \
 && LIBC="$(apt-cache policy libc6:amd64 | sed -n 's/ *Candidate: //p')" \
 && apt-get install -y --no-install-recommends "libc6:arm64=$LIBC" "libc6-dev:arm64=$LIBC" \
 && apt-get install -y --no-install-recommends \
        libgbm-dev:arm64 \
        libdrm-dev:arm64 \
        libseat-dev:arm64 \
        libinput-dev:arm64 \
        libudev-dev:arm64 \
        libxkbcommon-dev:arm64 \
        libwayland-dev:arm64 \
        libpulse-dev:arm64 \
        libpam0g-dev:arm64 \
 && rm -rf /var/lib/apt/lists/*
