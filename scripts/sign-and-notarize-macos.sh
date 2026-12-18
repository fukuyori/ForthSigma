#!/usr/bin/env bash
# sign-and-notarize-macos.sh
# Build, code-sign, notarize and staple the FORTH/Sigma macOS .pkg installer.
#
# Builds sigma with 'zig build -Doptimize=fast' for each architecture, joins the
# builds into one executable with lipo, signs it (Developer ID Application,
# hardened runtime; the full version with scripts/sigma-macos.entitlements, so
# that it can load the SDL3 of Homebrew or MacPorts for gamepads), wraps it into a signed .pkg (Developer ID Installer) that
# installs /usr/local/bin/sigma and /usr/local/share/doc/sigma, submits the .pkg
# for notarization and staples the ticket. The FORTH 2012 profile is another
# package, which installs /usr/local/bin/sigma-forth2012 and
# /usr/local/share/doc/sigma-forth2012, so that both can be installed.
#
# The full version holds the libraries (include/*.fs) and the emulators (the
# files of scripts/emu-files.txt), as the full ZIPs do. The default FPATH looks
# in `include` beside the executable, so the executable and `include` are in
# /usr/local/lib/sigma, and /usr/local/bin/sigma is a symbolic link to the
# executable: Sigma takes the directory the link points into as its own.
#
# Usage:
#   ./scripts/sign-and-notarize-macos.sh [options]
#
# Options:
#   --version X.Y.Z          Version of the package (default: VERSION)
#   --arch ARCH              universal, arm64 or x86_64 (default: universal)
#   --variant VARIANT        full, forth2012 or both (default: both); forth2012
#                            leaves out the graphics, sound and extension words
#                            (-Dgraphics=false -Daudio=false -Dextension=false)
#   --identity ID            "Developer ID Application: ..." identity
#                            (default: $SIGMA_SIGN_IDENTITY, else auto-detect)
#   --installer-identity ID  "Developer ID Installer: ..." identity
#                            (default: $SIGMA_INSTALLER_IDENTITY, else auto-detect)
#   --profile NAME           notarytool keychain profile
#                            (default: $SIGMA_NOTARY_PROFILE, else auto-detect
#                            by probing common profile names)
#   --apple-id ID            Apple ID          (default: $SIGMA_APPLE_ID)
#   --team-id ID             Team ID           (default: $SIGMA_TEAM_ID)
#   --password PW            App-specific pass (default: $SIGMA_APP_PASSWORD)
#   --skip-notarize          Sign only, skip notarization and stapling
#
# Credentials: either store a keychain profile once:
#   xcrun notarytool store-credentials notarytool --apple-id <id> --team-id <team> --password <app-pw>
# (profiles named 'notarytool', 'sigma' or 'notary' are auto-detected; other
# names need --profile), or pass --apple-id/--team-id/--password directly.
#
# The oldest macOS the program runs on is $SIGMA_MACOS_MIN (default: 11.0).
#
# Output:
#   dist/pkg/sigma-<version>-macos-<arch>[-forth2012].pkg  (signed, notarized, stapled)

set -euo pipefail
# Keep an absolute script path so --help also works from scripts/ or another cwd.
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SCRIPT_PATH="$SCRIPT_DIR/$(basename "${BASH_SOURCE[0]}")"
cd "$SCRIPT_DIR/.."

VERSION=""
ARCH=universal
VARIANT=both
IDENTITY="${SIGMA_SIGN_IDENTITY:-}"
INSTALLER_IDENTITY="${SIGMA_INSTALLER_IDENTITY:-}"
PROFILE="${SIGMA_NOTARY_PROFILE:-}"
APPLE_ID="${SIGMA_APPLE_ID:-}"
TEAM_ID="${SIGMA_TEAM_ID:-}"
APP_PASSWORD="${SIGMA_APP_PASSWORD:-}"
MACOS_MIN="${SIGMA_MACOS_MIN:-11.0}"
SKIP_NOTARIZE=0
BASE_IDENTIFIER=io.github.fukuyori.sigma
OUTPUT_DIR=dist/pkg
WORK_DIR=.work/pkg

while [[ $# -gt 0 ]]; do
    case "$1" in
        --version|--arch|--variant|--identity|--installer-identity|--profile|--apple-id|--team-id|--password)
            if [[ $# -lt 2 || -z "$2" || "$2" == --* ]]; then
                echo "Error: $1 needs a value." >&2
                exit 1
            fi
            case "$1" in
                --version)            VERSION="$2" ;;
                --arch)               ARCH="$2" ;;
                --variant)            VARIANT="$2" ;;
                --identity)           IDENTITY="$2" ;;
                --installer-identity) INSTALLER_IDENTITY="$2" ;;
                --profile)            PROFILE="$2" ;;
                --apple-id)           APPLE_ID="$2" ;;
                --team-id)            TEAM_ID="$2" ;;
                --password)           APP_PASSWORD="$2" ;;
            esac
            shift 2 ;;
        --skip-notarize)      SKIP_NOTARIZE=1; shift ;;
        -h|--help)            sed -n '2,/^set -euo pipefail/{ /^set -euo pipefail/d; p; }' "$SCRIPT_PATH" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Error: unknown option: $1" >&2; exit 1 ;;
    esac
done

echo "=== FORTH/Sigma macOS Sign & Notarize ==="

if [[ -z "$VERSION" ]]; then
    VERSION=$(tr -d '\r\n' < VERSION)
fi
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Error: invalid version '$VERSION'. Expected MAJOR.MINOR.PATCH." >&2
    exit 1
fi
if ! [[ "$MACOS_MIN" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
    echo "Error: invalid SIGMA_MACOS_MIN '$MACOS_MIN'. Expected a macOS version such as 11.0." >&2
    exit 1
fi
case "$ARCH" in
    universal) ZIG_ARCHS="aarch64 x86_64"; HOST_ARCHS="arm64,x86_64" ;;
    arm64)     ZIG_ARCHS="aarch64";        HOST_ARCHS="arm64" ;;
    x86_64)    ZIG_ARCHS="x86_64";         HOST_ARCHS="x86_64" ;;
    *) echo "Error: invalid --arch '$ARCH'. Expected universal, arm64 or x86_64." >&2; exit 1 ;;
esac
case "$VARIANT" in
    full)      VARIANTS="full" ;;
    forth2012) VARIANTS="forth2012" ;;
    both)      VARIANTS="full forth2012" ;;
    *) echo "Error: invalid --variant '$VARIANT'. Expected full, forth2012 or both." >&2; exit 1 ;;
esac
required_tools=(zig lipo pkgbuild productbuild codesign pkgutil xattr shasum xcrun)
if [[ -z "$IDENTITY" || -z "$INSTALLER_IDENTITY" ]]; then required_tools+=(security); fi
if [[ $SKIP_NOTARIZE -eq 0 ]]; then required_tools+=(spctl /usr/bin/python3); fi
for tool in "${required_tools[@]}"; do
    if ! command -v "$tool" > /dev/null; then
        echo "Error: $tool not found in PATH." >&2
        exit 1
    fi
done
# The macOS SDK, for the CoreFoundation and IOKit frameworks the gamepad code links.
if ! MACOS_SDK=$(xcrun --sdk macosx --show-sdk-path 2> /dev/null) || [[ ! -d "$MACOS_SDK" ]]; then
    echo "Error: no macOS SDK found. Install Xcode or the Command Line Tools." >&2
    exit 1
fi
echo "Version: $VERSION ($ARCH, $VARIANT, macOS $MACOS_MIN or later)"

# ── Resolve signing identities ───────────────────────────────────────────
if [[ -z "$IDENTITY" ]]; then
    IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null \
        | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)
    if [[ -z "$IDENTITY" ]]; then
        echo "Error: no 'Developer ID Application' identity found in keychain." >&2
        echo "Specify one with --identity or \$SIGMA_SIGN_IDENTITY." >&2
        exit 1
    fi
    echo "Auto-detected identity: $IDENTITY"
fi

if [[ -z "$INSTALLER_IDENTITY" ]]; then
    INSTALLER_IDENTITY=$(security find-identity -v 2>/dev/null \
        | sed -n 's/.*"\(Developer ID Installer: [^"]*\)".*/\1/p' | head -1)
    if [[ -z "$INSTALLER_IDENTITY" ]]; then
        echo "Error: no 'Developer ID Installer' identity found in keychain." >&2
        echo "Specify one with --installer-identity or \$SIGMA_INSTALLER_IDENTITY." >&2
        exit 1
    fi
    echo "Auto-detected installer identity: $INSTALLER_IDENTITY"
fi

# ── Notary credential check (before doing any work) ──────────────────────
notary_args=()
if [[ $SKIP_NOTARIZE -eq 0 ]]; then
    if [[ -z "$PROFILE" && -z "$APPLE_ID" && -z "$TEAM_ID" && -z "$APP_PASSWORD" ]]; then
        # Only select a profile when the credential check succeeds. Network or
        # authentication failures must not be treated as evidence of a valid profile.
        for candidate in notarytool sigma notary; do
            if xcrun notarytool history --keychain-profile "$candidate" > /dev/null 2>&1; then
                PROFILE="$candidate"
                echo "Auto-detected notary profile: $PROFILE"
                break
            fi
        done
    fi
    if [[ -n "$PROFILE" ]]; then
        notary_args=(--keychain-profile "$PROFILE")
    elif [[ -n "$APPLE_ID" && -n "$TEAM_ID" && -n "$APP_PASSWORD" ]]; then
        notary_args=(--apple-id "$APPLE_ID" --team-id "$TEAM_ID" --password "$APP_PASSWORD")
    else
        echo "Error: no notarization credentials." >&2
        echo "Use --profile NAME (see 'xcrun notarytool store-credentials')" >&2
        echo "or --apple-id/--team-id/--password." >&2
        exit 1
    fi
fi

mkdir -p "$OUTPUT_DIR" "$WORK_DIR"
PKG_FILES=()
PKG_ROOT=""
cleanup() {
    if [[ -n "$PKG_ROOT" ]]; then rm -rf "$PKG_ROOT"; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

for this_variant in $VARIANTS; do
    if [[ "$this_variant" == full ]]; then
        PROFILE_ARGS=(); SUFFIX=""; TITLE_SUFFIX=""
        # The hardened runtime refuses a library signed by another team, and the
        # gamepad words load SDL3 from Homebrew or MacPorts: without this
        # entitlement GAMEPAD-POLL gives -1. The FORTH 2012 profile has no gamepads.
        SIGN_ARGS=(--entitlements "$SCRIPT_DIR/sigma-macos.entitlements")
    else
        PROFILE_ARGS=(-Dgraphics=false -Daudio=false -Dextension=false)
        SUFFIX="-forth2012"; TITLE_SUFFIX=" (FORTH 2012)"
        SIGN_ARGS=()
    fi
    # The command and the documents have the profile's own names, and the package
    # its own identifier, so that installing one never replaces the other.
    COMMAND="sigma$SUFFIX"
    PKG_IDENTIFIER="$BASE_IDENTIFIER${SUFFIX:+.forth2012}"
    NAME="sigma-$VERSION-macos-$ARCH$SUFFIX"
    echo ""
    echo "=== $NAME ==="

    # ── 1. Build each architecture and join them ─────────────────────────
    echo "Building ..."
    slices=()
    for zig_arch in $ZIG_ARCHS; do
        prefix="$WORK_DIR/build-$zig_arch$SUFFIX"
        rm -rf "$prefix"
        # An explicit target builds for the baseline CPU of that architecture.
        # Zig takes it for a cross build and searches no SDK by itself, so the
        # SDK is given as the sysroot: build.zig reads the frameworks under it.
        zig build -Doptimize=fast ${PROFILE_ARGS[@]+"${PROFILE_ARGS[@]}"} \
            "-Dtarget=$zig_arch-macos.$MACOS_MIN" --sysroot "$MACOS_SDK" --prefix "$prefix"
        slices+=("$prefix/bin/sigma")
    done
    BINARY="$WORK_DIR/sigma$SUFFIX"
    lipo -create "${slices[@]}" -output "$BINARY"
    echo "Binary:  $BINARY ($(lipo -archs "$BINARY"))"

    # ── 2. Code-sign the binary (hardened runtime) ───────────────────────
    echo "Signing binary ..."
    codesign --force --timestamp --options runtime ${SIGN_ARGS[@]+"${SIGN_ARGS[@]}"} \
        --identifier "$PKG_IDENTIFIER" --sign "$IDENTITY" "$BINARY"
    codesign --verify --strict --verbose=2 "$BINARY"
    # Run a slice for this host; a package for the other architecture cannot be
    # smoke-tested here without an emulator. Both the status and output must match.
    HOST_ARCH=$(uname -m)
    if [[ ",$HOST_ARCHS," == *",$HOST_ARCH,"* ]]; then
        if ! smoke_output=$("$BINARY" -e '1 2 + . BYE') || [[ "$smoke_output" != "3 " ]]; then
            echo "Error: the signed binary does not run: $BINARY" >&2
            exit 1
        fi
        # The signed binary must still load SDL3 (GAMEPAD-POLL gives -1 when it
        # cannot). Checked only when this Mac has SDL3 where sigma looks for it.
        if [[ "$this_variant" == full ]]; then
            sdl3=""
            for candidate in "${SIGMA_SDL3:-}" /opt/homebrew/opt/sdl3/lib/libSDL3.dylib \
                    /usr/local/opt/sdl3/lib/libSDL3.dylib /opt/local/lib/libSDL3.dylib; do
                if [[ -n "$candidate" && -f "$candidate" ]]; then sdl3="$candidate"; break; fi
            done
            if [[ -z "$sdl3" ]]; then
                echo "Skipping gamepad check: no SDL3 on this Mac."
            elif ! pad_output=$("$BINARY" -e 'REQUIRE-GRAPHICS ALSO GRAPHICS GAMEPAD-POLL . BYE') \
                    || [[ "$pad_output" == "-1 " || -z "$pad_output" ]]; then
                echo "Error: the signed binary cannot load SDL3 ($sdl3): GAMEPAD-POLL gave '$pad_output'." >&2
                exit 1
            else
                echo "Gamepad check OK: SDL3 loads ($sdl3)."
            fi
        fi
    else
        echo "Skipping execution check: $HOST_ARCH is not in $HOST_ARCHS."
    fi
    echo "Signature OK"

    # ── 3. Build the signed .pkg ─────────────────────────────────────────
    echo "Building signed .pkg ..."
    PKG_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/sigma-pkgroot.XXXXXX")
    mkdir -p "$PKG_ROOT/usr/local/bin" "$PKG_ROOT/usr/local/share/doc/$COMMAND"
    cp -X LICENSE THIRD_PARTY_NOTICES.md README.md \
        "$PKG_ROOT/usr/local/share/doc/$COMMAND/"
    if [[ "$this_variant" == full ]]; then
        # The libraries and the emulators need full Sigma. The default FPATH is the
        # working directory, then `include` beside the executable, and a directory
        # /usr/local/bin/include would be shared with other programs: the
        # executable and its `include` go in /usr/local/lib/sigma, and the command
        # is a symbolic link, which Sigma follows to find its own directory.
        LIBRARY_DIR="$PKG_ROOT/usr/local/lib/$COMMAND"
        mkdir -p "$LIBRARY_DIR/include"
        cp -X "$BINARY" "$LIBRARY_DIR/$COMMAND"
        chmod 755 "$LIBRARY_DIR/$COMMAND"
        ln -s "../lib/$COMMAND/$COMMAND" "$PKG_ROOT/usr/local/bin/$COMMAND"
        cp -X include/*.fs "$LIBRARY_DIR/include/"
        # The lines of emu-files.txt are patterns, so $pattern is not quoted.
        while read -r pattern; do
            [[ -n "$pattern" ]] || continue
            matched=0
            for file in $pattern; do
                [[ -f "$file" ]] || continue
                matched=1
                mkdir -p "$LIBRARY_DIR/include/$(dirname "$file")"
                cp -X "$file" "$LIBRARY_DIR/include/$file"
            done
            if [[ $matched -eq 0 ]]; then
                echo "Error: no file matches '$pattern' of scripts/emu-files.txt." >&2
                exit 1
            fi
        done < <(tr -d '\r' < scripts/emu-files.txt)
        find "$LIBRARY_DIR/include" -type d -exec chmod 755 {} +
        find "$LIBRARY_DIR/include" -type f -exec chmod 644 {} +
        # The staged command must find a library from another directory, as the
        # installed one will.
        if [[ ",$HOST_ARCHS," == *",$HOST_ARCH,"* ]]; then
            if ! library_output=$(cd "$WORK_DIR" && "$PKG_ROOT/usr/local/bin/$COMMAND" \
                    -e 'REQUIRE msx-sound.fs .( LIBRARY-OK) BYE') \
                    || [[ "$library_output" != *LIBRARY-OK* ]]; then
                echo "Error: the packaged $COMMAND does not find its libraries: '$library_output'." >&2
                exit 1
            fi
            echo "Library check OK: REQUIRE msx-sound.fs loads from another directory."
        fi
        # The examples require full Sigma too.
        mkdir -p "$PKG_ROOT/usr/local/share/doc/$COMMAND/examples"
        cp -X examples/*.fs "$PKG_ROOT/usr/local/share/doc/$COMMAND/examples/"
        chmod 644 "$PKG_ROOT/usr/local/share/doc/$COMMAND/examples/"*
    else
        cp -X "$BINARY" "$PKG_ROOT/usr/local/bin/$COMMAND"
        chmod 755 "$PKG_ROOT/usr/local/bin/$COMMAND"
    fi
    chmod 644 "$PKG_ROOT/usr/local/share/doc/$COMMAND/"*.md \
        "$PKG_ROOT/usr/local/share/doc/$COMMAND/LICENSE"
    # Strip extended attributes so pkgbuild does not emit AppleDouble (._*) files
    xattr -cr "$PKG_ROOT"

    COMPONENT="$WORK_DIR/$NAME-component.pkg"
    rm -f "$COMPONENT"
    pkgbuild \
        --root "$PKG_ROOT" \
        --identifier "$PKG_IDENTIFIER" \
        --version "$VERSION" \
        --install-location / \
        --ownership recommended \
        "$COMPONENT"
    rm -rf "$PKG_ROOT"
    PKG_ROOT=""

    # The distribution adds the title, the license page and the system checks.
    RESOURCES="$WORK_DIR/resources"
    rm -rf "$RESOURCES"
    mkdir -p "$RESOURCES"
    cp -X LICENSE "$RESOURCES/LICENSE.txt"
    DISTRIBUTION="$WORK_DIR/distribution.xml"
    cat > "$DISTRIBUTION" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
    <title>FORTH/Σ $VERSION$TITLE_SUFFIX</title>
    <license file="LICENSE.txt"/>
    <options customize="never" require-scripts="false" hostArchitectures="$HOST_ARCHS"/>
    <domains enable_localSystem="true"/>
    <volume-check>
        <allowed-os-versions><os-version min="$MACOS_MIN"/></allowed-os-versions>
    </volume-check>
    <choices-outline><line choice="default"><line choice="$PKG_IDENTIFIER"/></line></choices-outline>
    <choice id="default"/>
    <choice id="$PKG_IDENTIFIER" visible="false"><pkg-ref id="$PKG_IDENTIFIER"/></choice>
    <pkg-ref id="$PKG_IDENTIFIER" version="$VERSION" onConclusion="none">$(basename "$COMPONENT")</pkg-ref>
</installer-gui-script>
EOF

    PKG_FILE="$OUTPUT_DIR/$NAME.pkg"
    rm -f "$PKG_FILE"
    productbuild \
        --distribution "$DISTRIBUTION" \
        --resources "$RESOURCES" \
        --package-path "$WORK_DIR" \
        --sign "$INSTALLER_IDENTITY" \
        --timestamp \
        "$PKG_FILE"
    pkgutil --check-signature "$PKG_FILE" | sed -n '1,3p'
    echo "Package: $PKG_FILE"

    # ── 4. Notarize and staple ───────────────────────────────────────────
    if [[ $SKIP_NOTARIZE -eq 1 ]]; then
        echo "Skipping notarization (--skip-notarize)"
    else
        echo "Submitting for notarization (this may take a few minutes) ..."
        result=$(xcrun notarytool submit "$PKG_FILE" "${notary_args[@]}" --wait --output-format json)
        status=$(echo "$result" | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin).get("status",""))')
        submission_id=$(echo "$result" | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin).get("id",""))')
        echo "Submission $submission_id: $status"
        if [[ "$status" != "Accepted" ]]; then
            echo "Notarization failed — fetching log:" >&2
            xcrun notarytool log "$submission_id" "${notary_args[@]}" >&2 || true
            exit 1
        fi

        echo "Stapling ticket ..."
        xcrun stapler staple "$PKG_FILE"

        echo "Verifying with Gatekeeper ..."
        spctl --assess --type install -vv "$PKG_FILE"
    fi
    PKG_FILES+=("$PKG_FILE")
done

echo ""
echo "=== Done ==="
for PKG_FILE in "${PKG_FILES[@]}"; do
    echo "Distribution package: $PKG_FILE ($(du -h "$PKG_FILE" | cut -f1))"
    echo "SHA256 $(shasum -a 256 "$PKG_FILE" | cut -d ' ' -f 1)"
done
