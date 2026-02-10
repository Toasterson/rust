FROM ubuntu:24.04

COPY scripts/cross-apt-packages.sh /tmp/
RUN bash /tmp/cross-apt-packages.sh

# Required gcc dependencies.
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
    libgmp-dev \
    libmpfr-dev \
    libmpc-dev \
    && rm -rf /var/lib/apt/lists/*

COPY scripts/shared.sh /tmp/
COPY scripts/illumos-toolchain.sh /tmp/

RUN bash /tmp/illumos-toolchain.sh sparcv9 sysroot
RUN bash /tmp/illumos-toolchain.sh sparcv9 binutils
RUN bash /tmp/illumos-toolchain.sh sparcv9 gcc
RUN bash /tmp/illumos-toolchain.sh sparcv9 zlib
RUN bash /tmp/illumos-toolchain.sh sparcv9 openssl

COPY scripts/sccache.sh /scripts/
RUN sh /scripts/sccache.sh

COPY scripts/cmake.sh /scripts/
RUN /scripts/cmake.sh

# In Ubuntu 24.04 and later, there is often a default 'ubuntu' user with UID/GID 1000.
# We check if they exist and rename/use them, or create them if they don't.
RUN if getent group 1000; then \
        groupmod -n rustbuild $(getent group 1000 | cut -d: -f1); \
    else \
        groupadd -g 1000 rustbuild; \
    fi && \
    if getent passwd 1000; then \
        usermod -l rustbuild -m -d /home/rustbuild $(getent passwd 1000 | cut -d: -f1); \
    else \
        useradd -u 1000 -g rustbuild -m rustbuild; \
    fi

ENV CARGO_HOME=/cargo
RUN mkdir /cargo && chown rustbuild:rustbuild /cargo

# We need to use NO_CHANGE_USER because we're not running as root.
# This tells src/ci/run.sh not to try to use useradd/su.
ENV NO_CHANGE_USER=1

RUN mkdir /home/rustbuild/.cargo && \
    chown rustbuild:rustbuild /home/rustbuild/.cargo && \
    echo '[safe]\n\tdirectory = *' > /home/rustbuild/.gitconfig && \
    chown rustbuild:rustbuild /home/rustbuild/.gitconfig

USER rustbuild

# Use large PIC model and v9 CPU to avoid relocation issues on SPARC.
# We also explicitly use the sun-solaris target triple which matches the toolchain.
ENV \
    AR_sparcv9_unknown_illumos=sparcv9-illumos-ar \
    RANLIB_sparcv9_unknown_illumos=sparcv9-illumos-ranlib \
    CC_sparcv9_unknown_illumos=sparcv9-illumos-gcc \
    CXX_sparcv9_unknown_illumos=sparcv9-illumos-g++ \
    CFLAGS_sparcv9_unknown_illumos="-fPIC" \
    CXXFLAGS_sparcv9_unknown_illumos="-fPIC" \
    LDFLAGS_sparcv9_unknown_illumos="-fPIC -L/opt/illumos/sparcv9/sysroot/usr/lib/sparcv9" \
    BOOTSTRAP_SKIP_TARGET_SANITY=1 \
    SPARCV9_UNKNOWN_ILLUMOS_OPENSSL_STATIC=1 \
    SPARCV9_UNKNOWN_ILLUMOS_OPENSSL_DIR=/opt/illumos/sparcv9/sysroot/usr \
    SPARCV9_UNKNOWN_ILLUMOS_OPENSSL_NO_VENDOR=1

ENV HOSTS=sparcv9-unknown-illumos

# We limit LLVM targets to only Sparc to keep the binary small enough
# to avoid GOT relocation truncation errors on SPARC v9.
ENV RUST_CONFIGURE_ARGS --enable-extended --disable-docs \
    --set llvm.targets="Sparc" \
    --set llvm.experimental-targets="" \
    --set llvm.link-shared=false
ENV SCRIPT python3 ../x.py dist --host $HOSTS --target $HOSTS
