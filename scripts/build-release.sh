#!/usr/bin/env bash
# build-release.sh
# Build the FORTH/Sigma release executables on Linux and macOS, as
# build-release.ps1 does on Windows.
#
# Builds the full Sigma and the Forth 2012 profile. The Forth 2012 profile keeps
# standard word sets, including floating point and files, while leaving out
# graphics, audio, and Sigma's extension vocabulary.
#
# build-zip.sh and sign-and-notarize-macos.sh do not compile: they package what this
# script puts in dist/build. Without --output, --forth2012-output, --target and
# --platform it builds there what this machine packages (on a Mac, arm64; on
# Linux, its own CPU), and this machine's executables also in dist/release.
#
# Usage:
#   ./scripts/build-release.sh [options]
#
# Options:
#   --output DIR           Where the full version goes (default: dist/release)
#   --forth2012-output DIR Where the Forth 2012 profile goes
#                          (default: dist/release-forth2012)
#   --target TRIPLE        Zig target, such as x86_64-linux-musl,
#                          aarch64-linux-musl or aarch64-macos (a macOS target only
#                          on macOS; default: on Linux, the musl target of
#                          this machine's CPU, and on macOS this machine's
#                          CPU for macOS 11.0 or later, as the released
#                          executables are built; elsewhere this machine,
#                          with the baseline CPU)
#   --platform PLATFORM    Build only for packaging, into dist/build:
#                          linux-x86_64, linux-arm64, macos-arm64,
#                          macos-x86_64 (for a universal package), or all
#                          (the first three); macOS ones only on macOS
#   --variant VARIANT      both, full or forth2012 (default: both)
#
# Output:
#   <output>/bin/sigma and <forth2012-output>/bin/sigma (sigma.exe for a Windows
#   target)
#   dist/build/<platform>[-forth2012]/bin/sigma for packaging
#
# The oldest macOS the macOS executables run on is $SIGMA_MACOS_MIN (default: 11.0).

set -euo pipefail

OUTPUT=""
FORTH2012_OUTPUT=""
TARGET=""
PLATFORM=""
VARIANT=both

while [[ $# -gt 0 ]]; do
    case "$1" in
        --output|--forth2012-output|--target|--platform|--variant)
            if [[ $# -lt 2 ]]; then
                echo "Error: $1 needs a value." >&2
                exit 1
            fi
            case "$1" in
                --output)         OUTPUT="$2" ;;
                --forth2012-output) FORTH2012_OUTPUT="$2" ;;
                --target)         TARGET="$2" ;;
                --platform)       PLATFORM="$2" ;;
                --variant)        VARIANT="$2" ;;
            esac
            shift 2 ;;
        -h|--help) sed -n '2,/^set -euo pipefail/{ /^set -euo pipefail/d; p; }' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Error: unknown option: $1" >&2; exit 1 ;;
    esac
done

case "$VARIANT" in
    both|full|forth2012) ;;
    *) echo "Error: invalid --variant '$VARIANT'. Expected both, full or forth2012." >&2; exit 1 ;;
esac
if [[ -n "$PLATFORM" && -n "$OUTPUT$FORTH2012_OUTPUT$TARGET" ]]; then
    echo "Error: --platform cannot be given with --output, --forth2012-output or --target." >&2
    exit 1
fi
# Without options about what to build and where, build for packaging too.
PACKAGING=0
if [[ -z "$OUTPUT$FORTH2012_OUTPUT$TARGET" ]]; then PACKAGING=1; fi
if ! command -v zig > /dev/null; then
    echo "Error: zig not found in PATH." >&2
    exit 1
fi

# The output directories are as the caller gave them, from where the script was
# called; the build runs from the repository root.
absolute() {
    case "$1" in
        /*) printf '%s\n' "$1" ;;
        *)  printf '%s\n' "$PWD/$1" ;;
    esac
}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
if [[ -z "$OUTPUT" ]]; then OUTPUT="$ROOT/dist/release"; else OUTPUT=$(absolute "$OUTPUT"); fi
if [[ -z "$FORTH2012_OUTPUT" ]]; then FORTH2012_OUTPUT="$ROOT/dist/release-forth2012"; else FORTH2012_OUTPUT=$(absolute "$FORTH2012_OUTPUT"); fi
cd "$ROOT"
source scripts/release-builds.sh

# In WSL, a repository in a Windows folder (/mnt/c and the like, a 9p or drvfs mount)
# cannot hold Zig's local cache: Zig renames a directory into it, which fails there
# with AccessDenied. The cache then goes to the Linux file system; the output
# directories can stay in the Windows folder. ZIG_LOCAL_CACHE_DIR, when set, is kept.
if [[ -z "${ZIG_LOCAL_CACHE_DIR:-}" && "$(uname -s)" == Linux ]]; then
    filesystem=$(findmnt -n -o FSTYPE -T "$ROOT" 2> /dev/null || stat -f -c %T "$ROOT" 2> /dev/null || true)
    case "$filesystem" in
        9p|v9fs|drvfs|wslfs)
            export ZIG_LOCAL_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/forth-sigma/zig-cache"
            echo "Zig's local cache: $ZIG_LOCAL_CACHE_DIR (the repository is on a $filesystem mount)" >&2 ;;
    esac
fi

# The platform of this machine, when it is one that is packaged.
case "$(uname -s)-$(uname -m)" in
    Linux-x86_64)              HOST_PLATFORM=linux-x86_64 ;;
    Linux-aarch64|Linux-arm64) HOST_PLATFORM=linux-arm64 ;;
    Darwin-arm64)              HOST_PLATFORM=macos-arm64 ;;
    Darwin-x86_64)             HOST_PLATFORM=macos-x86_64 ;;
    *)                         HOST_PLATFORM="" ;;
esac
case "$PLATFORM" in
    "")
        case "$HOST_PLATFORM" in
            macos-*) PLATFORMS=macos-arm64 ;;
            *)       PLATFORMS="$HOST_PLATFORM" ;;
        esac ;;
    all) PLATFORMS="linux-x86_64 linux-arm64 macos-arm64" ;;
    *)
        if ! release_target "$PLATFORM" > /dev/null; then
            echo "Error: invalid --platform '$PLATFORM'. Expected linux-x86_64, linux-arm64, macos-arm64, macos-x86_64 or all." >&2
            exit 1
        fi
        PLATFORMS="$PLATFORM" ;;
esac

# On Linux the default is the static musl build of this machine's CPU, the form the
# released executables have. It uses the C headers that come with Zig, so the build
# does not depend on the C library's headers of the distribution (a build for the
# machine itself failed on them: 'gnu/stubs-32.h' not found). On macOS the default
# names the oldest macOS, as the released executables do.
if [[ -z "$TARGET" && -n "$HOST_PLATFORM" ]]; then TARGET=$(release_target "$HOST_PLATFORM"); fi

case "$TARGET" in
    *windows*) EXECUTABLE=sigma.exe ;;
    *)         EXECUTABLE=sigma ;;
esac

# An explicit macOS target is a cross build to Zig, which then searches no SDK for
# the CoreFoundation and IOKit frameworks the gamepad code links. Such a build is
# made on a Mac, with the SDK given as the sysroot (build.zig reads the frameworks
# under it).
SYSROOT=""
if [[ "$TARGET" == *macos* && -z "$PLATFORM" ]] || [[ $PACKAGING -eq 1 && "$PLATFORMS" == *macos* ]]; then
    if [[ "$(uname -s)" != Darwin ]]; then
        echo "Error: a macOS target is built on macOS, which has the SDK." >&2
        exit 1
    fi
    if ! SYSROOT=$(xcrun --sdk macosx --show-sdk-path 2> /dev/null) || [[ ! -d "$SYSROOT" ]]; then
        echo "Error: no macOS SDK found. Install Xcode or the Command Line Tools." >&2
        exit 1
    fi
fi

# Builds one profile into the directory $1; $2 is full or forth2012.
build() {
    local arguments=(build -Doptimize=fast --prefix "$1")
    if [[ -n "$TARGET" ]]; then
        arguments+=("-Dtarget=$TARGET")
        if [[ "$TARGET" == *macos* ]]; then arguments+=(--sysroot "$SYSROOT"); fi
    else
        # Without a target, Zig builds for the CPU of this machine, and the program
        # can then fail on a CPU without the same instructions (AVX-512, for example).
        arguments+=(-Dcpu=baseline)
    fi
    if [[ "$2" == forth2012 ]]; then
        arguments+=(-Dgraphics=false -Daudio=false -Dextension=false)
    fi
    # zig's own output goes to standard error, so that only the paths are printed.
    zig "${arguments[@]}" >&2
    if [[ ! -f "$1/bin/$EXECUTABLE" ]]; then
        echo "Error: the release executable was not produced: $1/bin/$EXECUTABLE" >&2
        exit 1
    fi
    printf '%s\n' "$1/bin/$EXECUTABLE"
}

# Builds platform $1, profile $2 for the packaging scripts (see release-builds.sh).
build_for_packaging() {
    local TARGET EXECUTABLE=sigma directory
    TARGET=$(release_target "$1")
    directory="$ROOT/$(release_directory "$1" "$2")"
    rm -rf "$directory"
    mkdir -p "$directory"
    # The stamp gets its name only after the build, but keeps the time before it: a
    # source changed during the build counts as newer.
    printf '%s\n' "$TARGET" > "$directory/build-target.tmp"
    build "$directory" "$2"
    mv "$directory/build-target.tmp" "$directory/build-target"
}

if [[ $PACKAGING -eq 1 ]]; then
    for platform in $PLATFORMS; do
        if [[ "$VARIANT" != forth2012 ]]; then build_for_packaging "$platform" full; fi
        if [[ "$VARIANT" != full ]]; then build_for_packaging "$platform" forth2012; fi
    done
fi
# After a build for packaging, this machine's target comes from Zig's cache.
if [[ -z "$PLATFORM" ]]; then
    if [[ "$VARIANT" != forth2012 ]]; then build "$OUTPUT" full; fi
    if [[ "$VARIANT" != full ]]; then build "$FORTH2012_OUTPUT" forth2012; fi
fi
