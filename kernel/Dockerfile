# Taoci kernel builder: Debian testing (forky) amd64 with the tools to unpack
# Debian's linux source, build it with `make bindeb-pkg`, and test DKMS
# modules (NVIDIA, Broadcom) against the result. Used by kernel/build-kernel.sh.
FROM --platform=linux/amd64 debian:forky
ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8
RUN printf 'Types: deb deb-src\nURIs: http://deb.debian.org/debian\nSuites: forky\nComponents: main contrib non-free non-free-firmware\nSigned-By: /usr/share/keyrings/debian-archive-keyring.gpg\n' \
      > /etc/apt/sources.list.d/debian.sources \
 && rm -f /etc/apt/sources.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
      build-essential bc bison flex libssl-dev libelf-dev libdw-dev dwarves rsync cpio kmod dpkg-dev debhelper \
      python3 gawk openssl zstd xz-utils lz4 fakeroot ca-certificates curl patch \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /work
