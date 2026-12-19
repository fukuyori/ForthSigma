# release-builds.sh
# Where build-release.sh puts the executables that build-zip.sh and
# sign-and-notarize-macos.sh package. The three scripts source this file, from the
# repository root; it is not run by itself.
#
# Each platform and profile has its own directory, dist/build/<platform>[-forth2012],
# with bin/sigma and `build-target`: the Zig target of the build, in a file as old
# as the start of the build.

# The oldest macOS the macOS executables run on.
MACOS_MIN="${SIGMA_MACOS_MIN:-11.0}"
if ! [[ "$MACOS_MIN" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
    echo "Error: invalid SIGMA_MACOS_MIN '$MACOS_MIN'. Expected a macOS version such as 11.0." >&2
    exit 1
fi

# The Zig target of a platform; fails for an unknown one.
release_target() {
    case "$1" in
        linux-x86_64) echo x86_64-linux-musl ;;
        linux-arm64)  echo aarch64-linux-musl ;;
        macos-arm64)  echo "aarch64-macos.$MACOS_MIN" ;;
        macos-x86_64) echo "x86_64-macos.$MACOS_MIN" ;;
        *) return 1 ;;
    esac
}

# The directory of platform $1, profile $2 (full or forth2012).
release_directory() {
    if [[ "$2" == forth2012 ]]; then
        echo "dist/build/$1-forth2012"
    else
        echo "dist/build/$1"
    fi
}

# Stops unless the build of platform $1, profile $2 is there, is for the same
# target, and is newer than the files it is made from.
require_release() {
    local directory stamp problem="" newer
    directory=$(release_directory "$1" "$2")
    stamp="$directory/build-target"
    if [[ ! -f "$directory/bin/sigma" || ! -f "$stamp" ]]; then
        problem="there is no build in $directory"
    elif [[ "$(cat "$stamp")" != "$(release_target "$1")" ]]; then
        problem="the build in $directory is for $(cat "$stamp"), not $(release_target "$1")"
    else
        newer=$(find src build.zig VERSION LICENSE THIRD_PARTY_NOTICES.md -type f -newer "$stamp" | sed -n 1p)
        if [[ -n "$newer" ]]; then problem="$newer is newer than the build in $directory"; fi
    fi
    if [[ -n "$problem" ]]; then
        echo "Error: $problem." >&2
        echo "Run ./scripts/build-release.sh --platform $1 --variant $2 first." >&2
        exit 1
    fi
}
