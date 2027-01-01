#!/usr/bin/env bash
# build-deb.sh
# Build the FORTH/Sigma Debian packages (.deb) for Linux.
#
# Makes sigma_VERSION_ARCH.deb (the full version) and
# sigma-forth2012_VERSION_ARCH.deb (the Forth 2012 profile). The two packages
# can be installed together.
#
# The full package holds the same files as the full ZIP and the macOS package:
#   /usr/lib/sigma/sigma               the executable
#   /usr/lib/sigma/include             the libraries (include/*.fs) and the
#                                      emulators (the files of scripts/emu-files.txt)
#   /usr/bin/sigma                     a symbolic link to the executable
#   /usr/share/doc/sigma               copyright (LICENSE), THIRD_PARTY_NOTICES.md,
#                                      README.md and examples/*.fs
# The default FPATH looks in `include` beside the executable, and Sigma follows
# the symbolic link to find its own directory, so `REQUIRE msx-sound.fs` and
# `sigma emu/nes/play.fs` work from any directory.
#
# The Forth 2012 package holds /usr/bin/sigma-forth2012 and the documents in
# /usr/share/doc/sigma-forth2012.
#
# Each package also holds its entry for the desktop's list of applications and the
# icon, both with the package's name:
#   /usr/share/applications/PACKAGE.desktop
#   /usr/share/icons/hicolor/SIZExSIZE/apps/PACKAGE.png
#
# The executables are the static musl builds of build-release.sh, as in the ZIPs,
# so the packages depend on no other package.
#
# Usage:
#   ./scripts/build-deb.sh [options]
#
# Options:
#   --arch ARCH           amd64, arm64 or all (default: the architecture of
#                         this machine)
#   --output DIR          Where the packages go (default: dist/deb)
#   --variant VARIANT     both, full or forth2012 (default: both)
#   --maintainer TEXT     The Maintainer field, "Name <address>"
#                         (default: $DEB_MAINTAINER, or the project's address
#                         at GitHub)
#
# Zig builds for the other architecture too; a package for it is made but its
# executable is not run here.
#
# Output:
#   <output>/<package>_<version>_<arch>.deb, each followed by its SHA256

set -euo pipefail

ARCH=""
OUTPUT=""
VARIANT=both
MAINTAINER="${DEB_MAINTAINER:-fukuyori <fukuyori@users.noreply.github.com>}"
HOMEPAGE="https://github.com/fukuyori/ForthSigma"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --arch|--output|--variant|--maintainer)
            if [[ $# -lt 2 ]]; then
                echo "Error: $1 needs a value." >&2
                exit 1
            fi
            case "$1" in
                --arch)       ARCH="$2" ;;
                --output)     OUTPUT="$2" ;;
                --variant)    VARIANT="$2" ;;
                --maintainer) MAINTAINER="$2" ;;
            esac
            shift 2 ;;
        -h|--help) sed -n '2,47p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Error: unknown option: $1" >&2; exit 1 ;;
    esac
done

case "$OUTPUT" in
    "") ;;
    /*) ;;
    *)  OUTPUT="$PWD/$OUTPUT" ;;
esac
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
if [[ -z "$OUTPUT" ]]; then OUTPUT="$ROOT/dist/deb"; fi

# The version is always VERSION's, which the executable is built with too, so that the
# names of the packages and the executable inside them agree.
VERSION=$(tr -d '\r\n' < VERSION)
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Error: invalid version '$VERSION' in VERSION. Expected MAJOR.MINOR.PATCH." >&2
    exit 1
fi
case "$VARIANT" in
    both)      VARIANTS="full forth2012" ;;
    full)      VARIANTS="full" ;;
    forth2012) VARIANTS="forth2012" ;;
    *) echo "Error: invalid --variant '$VARIANT'. Expected both, full or forth2012." >&2; exit 1 ;;
esac
if [[ "$MAINTAINER" != *"<"*">"* || "$MAINTAINER" == *$'\n'* ]]; then
    echo "Error: invalid --maintainer '$MAINTAINER'. Expected \"Name <address>\"." >&2
    exit 1
fi

# The architecture of this machine, in Debian's name.
case "$(uname -m)" in
    x86_64)        HOST_ARCH=amd64 ;;
    aarch64|arm64) HOST_ARCH=arm64 ;;
    *)             HOST_ARCH="" ;;
esac
if [[ -z "$ARCH" ]]; then
    if [[ -z "$HOST_ARCH" ]]; then
        echo "Error: no package is made for $(uname -m). Give --arch." >&2
        exit 1
    fi
    ARCH="$HOST_ARCH"
fi
if [[ "$ARCH" == all ]]; then
    ARCHS="amd64 arm64"
else
    ARCHS="$ARCH"
fi

# The same targets as the ZIPs.
target_of() {
    case "$1" in
        amd64) echo x86_64-linux-musl ;;
        arm64) echo aarch64-linux-musl ;;
        *) echo "Error: invalid --arch '$1'. Expected amd64, arm64 or all." >&2; exit 1 ;;
    esac
}
for arch in $ARCHS; do
    target_of "$arch" > /dev/null
done

for tool in zig dpkg-deb; do
    if ! command -v "$tool" > /dev/null; then
        echo "Error: $tool not found in PATH." >&2
        exit 1
    fi
done
if command -v sha256sum > /dev/null; then
    sha256() { sha256sum "$1" | cut -d ' ' -f 1; }
else
    sha256() { shasum -a 256 "$1" | cut -d ' ' -f 1; }
fi
if ! ls examples/*.fs > /dev/null 2>&1; then
    echo "Error: no example programs in $ROOT/examples" >&2
    exit 1
fi
if ! ls include/*.fs > /dev/null 2>&1; then
    echo "Error: no libraries in $ROOT/include" >&2
    exit 1
fi

mkdir -p "$OUTPUT"
STAGING="$ROOT/.work/deb-staging"
for arch in $ARCHS; do
    target=$(target_of "$arch")
    release="$ROOT/.work/deb-release-$arch"
    forth2012_release="$ROOT/.work/deb-release-$arch-forth2012"
    "$ROOT/scripts/build-release.sh" --output "$release" --forth2012-output "$forth2012_release" \
        --target "$target" --variant "$VARIANT" > /dev/null

    for variant in $VARIANTS; do
        if [[ "$variant" == full ]]; then
            package=sigma
            title="FORTH Sigma"
            # The class of Sigma's own window, so that the desktop shows it as this
            # application.
            window_class="Sigma"
            comment="Forth 2012 system with graphics, audio and emulators"
            binary="$release/bin/sigma"
            summary="FORTH/Sigma, a Forth 2012 system with graphics, audio and emulators"
            description=" FORTH/Sigma is a Forth 2012 system. This package is the full version: the
 standard word sets, graphics, audio, the extension vocabulary, the libraries
 (include) and the emulators written in Forth (include/emu).
 .
 The example programs are in /usr/share/doc/sigma/examples."
        else
            package=sigma-forth2012
            title="FORTH Sigma 2012"
            window_class=""
            comment="Forth 2012 system, the standard word sets only"
            binary="$forth2012_release/bin/sigma"
            summary="FORTH/Sigma, the Forth 2012 profile"
            description=" FORTH/Sigma is a Forth 2012 system. This package is the Forth 2012 profile:
 the standard word sets, with floating point and files, without graphics,
 audio and Sigma's extension vocabulary.
 .
 The command is sigma-forth2012; it can be installed beside the full version
 (the package sigma)."
        fi
        name="${package}_${VERSION}_${arch}"
        root="$STAGING/$name"
        doc="$root/usr/share/doc/$package"

        rm -rf "$STAGING"
        mkdir -p "$root/DEBIAN" "$root/usr/bin" "$doc"
        # Debian names the license file `copyright`.
        cp LICENSE "$doc/copyright"
        cp THIRD_PARTY_NOTICES.md README.md "$doc/"
        if [[ "$variant" == full ]]; then
            # /usr/bin/include would be shared with other programs: the executable
            # and its `include` go in /usr/lib/sigma, and the command is a symbolic
            # link, which Sigma follows to find its own directory.
            library="$root/usr/lib/$package"
            mkdir -p "$library/include"
            cp "$binary" "$library/$package"
            ln -s "../lib/$package/$package" "$root/usr/bin/$package"
            cp include/*.fs "$library/include/"
            # The lines of emu-files.txt are patterns, so $pattern is not quoted.
            while read -r pattern; do
                [[ -n "$pattern" ]] || continue
                matched=0
                for file in $pattern; do
                    [[ -f "$file" ]] || continue
                    matched=1
                    mkdir -p "$library/include/$(dirname "$file")"
                    cp "$file" "$library/include/$file"
                done
                if [[ $matched -eq 0 ]]; then
                    echo "Error: no file matches '$pattern' of scripts/emu-files.txt." >&2
                    exit 1
                fi
            done < <(tr -d '\r' < scripts/emu-files.txt)
            # The examples require full Sigma too.
            mkdir "$doc/examples"
            cp examples/*.fs "$doc/examples/"
        else
            cp "$binary" "$root/usr/bin/$package"
        fi
        # The list of applications starts the command in a terminal.
        mkdir -p "$root/usr/share/applications"
        desktop="$root/usr/share/applications/$package.desktop"
        cat > "$desktop" <<EOF
[Desktop Entry]
Type=Application
Name=$title
GenericName=Forth System
Comment=$comment
Exec=$package
Icon=$package
Terminal=true
Categories=Development;
Keywords=forth;interpreter;compiler;programming;
EOF
        if [[ -n "$window_class" ]]; then
            echo "StartupWMClass=$window_class" >> "$desktop"
        fi
        for size in 16 32 48 256; do
            icons="$root/usr/share/icons/hicolor/${size}x${size}/apps"
            mkdir -p "$icons"
            cp "assets/icon/sigma-$size.png" "$icons/$package.png"
        done
        if command -v desktop-file-validate > /dev/null; then
            if ! desktop-file-validate "$desktop"; then
                echo "Error: $package.desktop is not valid." >&2
                exit 1
            fi
        else
            echo "Skipping the check of $package.desktop: desktop-file-validate not found." >&2
        fi
        # The modes do not depend on the umask or on the file system of the
        # repository.
        find "$root" -type d -exec chmod 755 {} +
        find "$root" -type f -exec chmod 644 {} +
        if [[ "$variant" == full ]]; then
            chmod 755 "$root/usr/lib/$package/$package"
        else
            chmod 755 "$root/usr/bin/$package"
        fi

        # The staged command must run, with the version of VERSION, and the full
        # one must find a library from another directory, as the installed one
        # will. A package for the other architecture cannot be run here.
        if [[ "$arch" == "$HOST_ARCH" && "$(uname -s)" == Linux ]]; then
            command="$root/usr/bin/$package"
            if ! version_output=$("$command" --version) || [[ "$version_output" != "$VERSION" ]]; then
                echo "Error: the packaged $package gives version '$version_output', not $VERSION." >&2
                exit 1
            fi
            if ! smoke_output=$("$command" -e '1 2 + . BYE') || [[ "$smoke_output" != "3 " ]]; then
                echo "Error: the packaged $package does not run: '$smoke_output'." >&2
                exit 1
            fi
            if [[ "$variant" == full ]]; then
                if ! library_output=$(cd "$STAGING" && "$command" \
                        -e 'REQUIRE msx-sound.fs .( LIBRARY-OK) BYE') \
                        || [[ "$library_output" != *LIBRARY-OK* ]]; then
                    echo "Error: the packaged $package does not find its libraries: '$library_output'." >&2
                    exit 1
                fi
            fi
        else
            echo "Skipping execution check: $package for $arch does not run on this machine." >&2
        fi

        # Installed-Size is in units of 1024 bytes, without the control files.
        installed_size=$(du -sk --exclude=DEBIAN "$root" | cut -f 1)
        cat > "$root/DEBIAN/control" <<EOF
Package: $package
Version: $VERSION
Architecture: $arch
Maintainer: $MAINTAINER
Installed-Size: $installed_size
Section: interpreters
Priority: optional
Homepage: $HOMEPAGE
Description: $summary
$description
EOF
        chmod 644 "$root/DEBIAN/control"

        # Files owned by root, and xz, which every dpkg reads (the default of
        # Ubuntu's dpkg-deb is zstd, which Debian's older dpkg does not read).
        rm -f "$OUTPUT/$name.deb"
        dpkg-deb --root-owner-group -Zxz --build "$root" "$OUTPUT/$name.deb" > /dev/null
        rm -rf "$STAGING"

        printf '%s\n' "$OUTPUT/$name.deb"
        printf 'SHA256 %s\n' "$(sha256 "$OUTPUT/$name.deb")"
    done
done
