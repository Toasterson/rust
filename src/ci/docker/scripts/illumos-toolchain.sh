#!/bin/bash

set -o errexit
set -o pipefail
set -o xtrace

source /tmp/shared.sh

ARCH="$1"
PHASE="$2"

JOBS="$(getconf _NPROCESSORS_ONLN)"

case "$ARCH" in
x86_64)
        SYSROOT_MACH='i386'
        ;;
sparcv9)
        SYSROOT_MACH='sparc'
        ;;
*)
        printf 'ERROR: unknown architecture: %s\n' "$ARCH"
        exit 1
esac

case "$ARCH" in
x86_64)
        BUILD_TARGET="$ARCH-pc-solaris2.11"
        ;;
sparcv9)
        BUILD_TARGET="$ARCH-sun-solaris2.11"
        ;;
esac

#
# The illumos and the Solaris build both use the same GCC-level host triple,
# though different versions of GCC are used and with different configure
# options.  To ensure as little accidental cross-pollination as possible, we
# build the illumos toolchain in a specific directory tree and just symlink the
# expected tools into /usr/local/bin at the end.  We omit /usr/local/bin from
# PATH here for similar reasons.
#
PREFIX="/opt/illumos/$ARCH"
export PATH="$PREFIX/bin:/usr/bin:/bin:/usr/sbin:/sbin"

#
# NOTE: The compiler version selected here is more specific than might appear.
# GCC 7.X releases do not appear to cross-compile correctly for Solaris
# targets, at least insofar as they refuse to enable TLS in libstdc++.  When
# changing the GCC version in future, one must carefully verify that TLS is
# enabled in all of the static libraries we intend to include in output
# binaries.
#
GCC_VERSION='13.4.0'
GCC_SUM='9c4ce6dbb040568fdc545588ac03c5cbc95a8dbf0c7aa490170843afb59ca8f5'
GCC_BASE="gcc-$GCC_VERSION"
GCC_TAR="gcc-$GCC_VERSION.tar.xz"
GCC_URL="https://ftp.gnu.org/gnu/gcc/$GCC_BASE/$GCC_TAR"

case "$ARCH" in
sparcv9)
    SYSROOT_URL='https://dlc.openindiana.aurora-opencloud.org/SPARC/illumos-sysroot-sparc-20260117-31d3d510d0-v1.tar.gz'
    SYSROOT_SUM='753ca4b2e24a2a2c3d3ac5de3a590c6b1a106f8fe5cbd89f78f70f80431cb027'
    ;;
*)
    SYSROOT_VER='20181213-de6af22ae73b-v1'
    SYSROOT_SUM='ee792d956dfa6967453cebe9286a149143290d296a8ce4b8a91d36bea89f8112'
    SYSROOT_TAR="illumos-sysroot-$SYSROOT_MACH-$SYSROOT_VER.tar.gz"
    SYSROOT_URL='https://github.com/illumos/sysroot/releases/download/'
    SYSROOT_URL+="$SYSROOT_VER/$SYSROOT_TAR"
    ;;
esac

SYSROOT_DIR="$PREFIX/sysroot"

BINUTILS_VERSION='2.40'
BINUTILS_SUM='f8298eb153a4b37d112e945aa5cb2850040bcf26a3ea65b5a715c83afe05e48a'
BINUTILS_BASE="binutils-$BINUTILS_VERSION"
BINUTILS_TAR="$BINUTILS_BASE.tar.bz2"
BINUTILS_URL="https://ftp.gnu.org/gnu/binutils/$BINUTILS_TAR"


case "$PHASE" in
sysroot)
        if [ "$ARCH" = "sparcv9" ]; then
                # The SPARC sysroot tarball has a 'sysroot/' prefix.
                download_tar_and_extract_into_dir "$SYSROOT_URL" "$SYSROOT_SUM" "$SYSROOT_DIR" --strip-components=1
        else
                download_tar_and_extract_into_dir "$SYSROOT_URL" "$SYSROOT_SUM" "$SYSROOT_DIR"
        fi
        ;;

binutils)
        download_tar_and_extract_into_dir "$BINUTILS_URL" "$BINUTILS_SUM" /ws/src/binutils
        mkdir -p /ws/build/binutils
        cd /ws/build/binutils
        "/ws/src/binutils/$BINUTILS_BASE/configure" \
            --prefix="$PREFIX" \
            --target="$BUILD_TARGET" \
            --program-prefix="$ARCH-illumos-" \
            --with-sysroot="$SYSROOT_DIR"

        make -j "$JOBS"

        mkdir -p "$PREFIX"
        make install

        cd /
        rm -rf /ws/src/binutils /ws/build/binutils
        ;;

gcc)
        download_tar_and_extract_into_dir "$GCC_URL" "$GCC_SUM" /ws/src/gcc
        mkdir -p /ws/build/gcc
        cd /ws/build/gcc
        export CFLAGS='-fPIC'
        export CXXFLAGS='-fPIC'
        export CXXFLAGS_FOR_TARGET='-fPIC'
        export CFLAGS_FOR_TARGET='-fPIC'
        export LDFLAGS_FOR_TARGET='-fPIC'
        "/ws/src/gcc/$GCC_BASE/configure" \
            --prefix="$PREFIX" \
            --target="$BUILD_TARGET" \
            --program-prefix="$ARCH-illumos-" \
            --with-sysroot="$SYSROOT_DIR" \
            --with-gnu-as \
            --with-gnu-ld \
            --disable-nls \
            --disable-libgomp \
            --disable-libquadmath \
            --disable-libssp \
            --disable-libvtv \
            --disable-libcilkrts \
            --disable-libada \
            --disable-libsanitizer \
            --disable-libquadmath-support \
            --disable-shared \
            --disable-multilib \
            --enable-tls \
            --enable-languages=c,c++

        make -j "$JOBS"

        mkdir -p "$PREFIX"
        make install

        #
        # Link toolchain commands into /usr/local/bin so that cmake and others
        # can find them:
        #
        (cd "$PREFIX/bin" && ls -U) | grep "^$ARCH-illumos-" |
            xargs -t -I% ln -s "$PREFIX/bin/%" '/usr/local/bin/'

        cd /
        rm -rf /ws/src/gcc /ws/build/gcc
        ;;

zlib)
        ZLIB_VERSION='1.3.1'
        ZLIB_SUM='9a93b2b7dfdac77ceba5a558a580e74667dd6fede4585b91eefb60f03b72df23'
        ZLIB_BASE="zlib-$ZLIB_VERSION"
        ZLIB_TAR="$ZLIB_BASE.tar.gz"
        ZLIB_URL="https://github.com/madler/zlib/releases/download/v$ZLIB_VERSION/$ZLIB_TAR"

        download_tar_and_extract_into_dir "$ZLIB_URL" "$ZLIB_SUM" /ws/src/zlib
        mkdir -p /ws/build/zlib
        cd /ws/build/zlib
        CHOST="$BUILD_TARGET" CC="$ARCH-illumos-gcc -m64" "/ws/src/zlib/$ZLIB_BASE/configure" \
            --prefix="$SYSROOT_DIR/usr"
        make -j "$JOBS"
        make install

        #
        # For 64-bit illumos/Solaris, 64-bit libraries should be in a
        # subdirectory (e.g., sparcv9 or 64). We ensure libz is where it's
        # expected.
        #
        if [ "$ARCH" = "sparcv9" ]; then
            mkdir -p "$SYSROOT_DIR/usr/lib/sparcv9"
            cp -P "$SYSROOT_DIR/usr/lib"/libz.so* "$SYSROOT_DIR/usr/lib/sparcv9/"
        elif [ "$ARCH" = "x86_64" ]; then
            mkdir -p "$SYSROOT_DIR/usr/lib/amd64"
            cp -P "$SYSROOT_DIR/usr/lib"/libz.so* "$SYSROOT_DIR/usr/lib/amd64/"
        fi

        cd /
        rm -rf /ws/src/zlib /ws/build/zlib
        ;;

openssl)
        OPENSSL_VERSION='3.4.1'
        OPENSSL_SUM='002a2d6b30b58bf4bea46c43bdd96365aaf8daa6c428782aa4feee06da197df3'
        OPENSSL_BASE="openssl-$OPENSSL_VERSION"
        OPENSSL_TAR="$OPENSSL_BASE.tar.gz"
        OPENSSL_URL="https://github.com/openssl/openssl/releases/download/$OPENSSL_BASE/$OPENSSL_TAR"

        download_tar_and_extract_into_dir "$OPENSSL_URL" "$OPENSSL_SUM" /ws/src/openssl
        cd "/ws/src/openssl/$OPENSSL_BASE"
        ./Configure solaris64-sparcv9-gcc \
            --prefix="$SYSROOT_DIR/usr" \
            --libdir=lib \
            --cross-compile-prefix="$ARCH-illumos-" \
            no-shared \
            no-tests
        make -j "$JOBS"
        make install_sw

        cd /
        rm -rf /ws/src/openssl
        ;;

*)
        printf 'ERROR: unknown phase "%s"\n' "$PHASE" >&2
        exit 100
        ;;
esac
