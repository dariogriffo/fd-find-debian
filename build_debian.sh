fd_find_VERSION=$1
BUILD_VERSION=$2
ARCH=${3:-amd64}  # Default to amd64 if no architecture specified

if [ -z "$fd_find_VERSION" ] || [ -z "$BUILD_VERSION" ]; then
    echo "Usage: $0 <fd_find_version> <build_version> [architecture]"
    echo "Example: $0 10.5.2 3 arm64"
    echo "Example: $0 10.5.2 3 all    # Build for all architectures"
    echo "Supported architectures: amd64, arm64, armhf, i386, all"
    exit 1
fi

# Function to map Debian architecture to upstream's glibc release tarball
get_fd_release() {
    local arch=$1
    case "$arch" in
        "amd64") echo "fd-v${fd_find_VERSION}-x86_64-unknown-linux-gnu" ;;
        "arm64") echo "fd-v${fd_find_VERSION}-aarch64-unknown-linux-gnu" ;;
        "armhf") echo "fd-v${fd_find_VERSION}-arm-unknown-linux-gnueabihf" ;;
        "i386")  echo "fd-v${fd_find_VERSION}-i686-unknown-linux-gnu" ;;
        *)       echo "" ;;
    esac
}

# glibc floor of upstream's binaries, measured per arch (readelf --dyn-syms):
# 2.18 on amd64/arm64/i386, 2.17 on armhf. Older than every supported suite.
get_fd_depends() {
    case "$1" in
        "armhf") echo "libc6 (>= 2.17), libgcc-s1 (>= 4.2)" ;;
        *)       echo "libc6 (>= 2.18), libgcc-s1 (>= 4.2)" ;;
    esac
}

# Function to build for a specific architecture
build_architecture() {
    local build_arch=$1
    local fd_release

    fd_release=$(get_fd_release "$build_arch")
    if [ -z "$fd_release" ]; then
        echo "❌ Unsupported architecture: $build_arch"
        echo "Supported architectures: amd64, arm64, armhf, i386"
        return 1
    fi

    echo "Building for architecture: $build_arch using $fd_release"

    # Clean up any previous builds for this architecture
    rm -rf "$fd_release" || true
    rm -f "${fd_release}.tar.gz" || true

    # Download and extract upstream's release tarball for this architecture
    if ! wget "https://github.com/sharkdp/fd/releases/download/v${fd_find_VERSION}/${fd_release}.tar.gz"; then
        echo "❌ Failed to download fd for $build_arch"
        return 1
    fi

    if ! tar -xzf "${fd_release}.tar.gz"; then
        echo "❌ Failed to extract fd for $build_arch"
        return 1
    fi

    rm -f "${fd_release}.tar.gz"

    for f in fd fd.1 CHANGELOG.md autocomplete/fd.bash autocomplete/_fd autocomplete/fd.fish; do
        if [ ! -f "$fd_release/$f" ]; then
            echo "❌ Unexpected tarball layout: $fd_release/$f not found"
            return 1
        fi
    done

    # One package for every suite: upstream ships one binary per architecture.
    FULL_VERSION="$fd_find_VERSION-${BUILD_VERSION}~griffo_${build_arch}"
    echo "  Building $FULL_VERSION"

    if ! docker build . -t "fd-find-$build_arch" \
        --build-arg fd_find_VERSION="$fd_find_VERSION" \
        --build-arg BUILD_VERSION="$BUILD_VERSION" \
        --build-arg FULL_VERSION="$FULL_VERSION" \
        --build-arg ARCH="$build_arch" \
        --build-arg FD_RELEASE="$fd_release" \
        --build-arg FD_DEPENDS="$(get_fd_depends "$build_arch")"; then
        echo "❌ Failed to build Docker image for $build_arch"
        return 1
    fi

    id="$(docker create "fd-find-$build_arch")"
    if ! docker cp "$id:/fd-find_$FULL_VERSION.deb" - > "./fd-find_$FULL_VERSION.deb"; then
        echo "❌ Failed to extract .deb package for $build_arch"
        return 1
    fi
    docker rm "$id" >/dev/null || true

    if ! tar -xf "./fd-find_$FULL_VERSION.deb"; then
        echo "❌ Failed to extract .deb contents for $build_arch"
        return 1
    fi

    # Clean up extracted directory
    rm -rf "$fd_release" || true

    echo "✅ Successfully built for $build_arch"
    return 0
}

# Main build logic
if [ "$ARCH" = "all" ]; then
    echo "🚀 Building fd-find $fd_find_VERSION-$BUILD_VERSION for all supported architectures..."
    echo ""

    # All supported architectures (the ones upstream publishes a Linux build for)
    ARCHITECTURES=("amd64" "arm64" "armhf" "i386")

    for build_arch in "${ARCHITECTURES[@]}"; do
        echo "==========================================="
        echo "Building for architecture: $build_arch"
        echo "==========================================="

        if ! build_architecture "$build_arch"; then
            echo "❌ Failed to build for $build_arch"
            exit 1
        fi

        echo ""
    done

    echo "🎉 All architectures built successfully!"
    echo "Generated packages:"
    ls -la fd-find_*.deb
else
    # Build for single architecture
    if ! build_architecture "$ARCH"; then
        exit 1
    fi
fi
