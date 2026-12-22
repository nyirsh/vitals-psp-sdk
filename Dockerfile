# vitals' PSP build environment: pspdev's toolchain (GCC for the Allegrex, newlib, the PSPSDK and
# pspdev's packages), as pspdev publishes it prebuilt for Ubuntu on both x86-64 and arm64, at a
# pinned release whose checksums are checked. pspdev's own image (pspdev/pspdev) is amd64 only, so on
# an arm64 host every build ran under emulation; this one is native on both. Ubuntu 26.04: the
# x86-64 archive needs glibc 2.42 (Ubuntu 24.04 has 2.39), and the arm64 one, built on 24.04, runs
# on it too.
#   docker build -t vitals-psp-sdk .
#   docker run --rm -v "$PWD":/src -w /src vitals-psp-sdk <command>
# Two stages: the release is downloaded, checked and unpacked in the first, so its archive never
# reaches the image; the image is the second, Ubuntu 26.04 with the toolchain and what vitals'
# builds and the toolchain's programs need.

# Run on the building machine's own architecture (an archive unpacks the same anywhere), which also
# keeps it out of emulation, where Ubuntu 26.04's tar fails ("Function not implemented")
FROM --platform=$BUILDPLATFORM ubuntu:26.04 AS toolchain

# pspdev's release (github.com/pspdev/pspdev/releases) and its archives' SHA-256, as GitHub lists them
ARG PSPDEV_RELEASE=v20261203
ARG PSPDEV_AMD64=pspdev-ubuntu-latest-x86_64.tar.gz
ARG PSPDEV_AMD64_SHA256=31a0ce300f9d8551fb0687a6272459216015dbdfabc2ecbfddb1ac4ce1e7d6b0
ARG PSPDEV_ARM64=pspdev-ubuntu-24.04-arm-arm64.tar.gz
ARG PSPDEV_ARM64_SHA256=7dc791c045bea6243fb6a7aa8100001a6024b13b80e83929d7c075c9a58461a6
# Set by Docker for the architecture being built (amd64 or arm64), whose archive is fetched
ARG TARGETARCH

RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates \
    && rm -rf /var/lib/apt/lists/*
RUN set -eu; \
    case "$TARGETARCH" in \
        amd64) archive=$PSPDEV_AMD64; sha256=$PSPDEV_AMD64_SHA256 ;; \
        arm64) archive=$PSPDEV_ARM64; sha256=$PSPDEV_ARM64_SHA256 ;; \
        *) echo "pspdev publishes no toolchain for $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    curl -fsSL --retry 3 -o /tmp/pspdev.tar.gz \
        "https://github.com/pspdev/pspdev/releases/download/$PSPDEV_RELEASE/$archive"; \
    echo "$sha256  /tmp/pspdev.tar.gz" | sha256sum -c -; \
    mkdir -p /usr/local/pspdev; \
    tar -xzf /tmp/pspdev.tar.gz -C /usr/local/pspdev --strip-components=1; \
    rm /tmp/pspdev.tar.gz; \
    test -x /usr/local/pspdev/bin/psp-gcc

FROM ubuntu:26.04
ENV DEBIAN_FRONTEND=noninteractive
# vitals' builds: make and CMake (Mbed TLS, curl), git (CMake's FetchContent), patch (the shared Mbed
# TLS patches), Python (psp/tools, a module's relocations rewritten in Sony's compact form) and xxd (a
# file as a C array); the libraries the toolchain's own programs (GCC, binutils, pspdev's tools) are linked with
RUN apt-get update && apt-get install -y --no-install-recommends \
        make cmake ninja-build git patch python3 xxd ca-certificates curl bash file pkg-config \
        libgmp10 libmpfr6 libmpc3 libisl23 zlib1g libzstd1 libelf1t64 libusb-1.0-0 libreadline8t64 \
        libncursesw6 libstdc++6 libarchive13t64 libcurl4t64 libssl3t64 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=toolchain /usr/local/pspdev /usr/local/pspdev
ENV PSPDEV=/usr/local/pspdev
ENV PATH=$PSPDEV/bin:$PATH
# Every program the toolchain has must find its libraries: a missing one fails the build here, not
# in vitals'
RUN set -eu; missing=0; \
    for f in "$PSPDEV"/bin/* "$PSPDEV"/libexec/gcc/*/*/*; do \
        [ -f "$f" ] && file -b "$f" | grep -q ELF || continue; \
        if ldd "$f" 2>/dev/null | grep -q "not found"; then echo "$f:"; ldd "$f" | grep "not found"; missing=1; fi; \
    done; \
    [ "$missing" = 0 ] && psp-gcc --version | head -n 1
