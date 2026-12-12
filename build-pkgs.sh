#!/bin/bash
# build-pkgs.sh - build installer packages of the vid2mos scripts, for Munki or another Mac
# management tool (or a double-click on one machine).
#
#   ./build-pkgs.sh                          both packages, unsigned, into ./build
#   ./build-pkgs.sh --only script            just the preview script's package
#   ./build-pkgs.sh --output-dir DIR         write them somewhere else
#   ./build-pkgs.sh --id-prefix com.example.vid2mos     your own package identifiers
#
# Two packages:
#   vid2mos-hardened-<version>.pkg  the preview script P5 runs, installed as
#                                   /Library/Scripts/vid2mos-hardened.sh. Its version is the
#                                   script's own VERSION, so Munki sees each new script as an update.
#   vid2mos-tools-<version>.pkg     the testing and survey scripts (batch, inspect, size and type
#                                   surveys, log summary, test runner, test suite, prepare-client),
#                                   installed in /Library/Scripts/vid2mos-tools/ with their own copy
#                                   of vid2mos-hardened.sh beside them, which batch-vid2mos.sh and
#                                   test-vid2mos.sh use. P5 keeps using /Library/Scripts/vid2mos-hardened.sh.
#                                   Its version is the script's version plus the number of commits
#                                   that changed these files (1.4.3.57), so a change to a tool alone
#                                   is still an update. Override with --tools-version.
#
# Each file is copied without extended attributes or resource forks (no quarantine or provenance
# flag), made mode 755, and packaged owned by root:wheel. The built package is opened again and its
# file list, modes and owners checked against what was staged. A .sha256.txt is written beside each.
#
# Signing: these packages are unsigned, which Munki installs without complaint. For a signed and
# notarized package, --sign hands each staged payload to build-sign-notarize-pkg.sh from
# mac-release-kit ($MAC_RELEASE_KIT, or a mac-release-kit folder beside this repo), which needs a
# "Developer ID Installer" identity in $MAC_PKG_SIGN_IDENTITY and a notarytool profile.
#
# Options:
#   --only script|tools      build one package
#   --output-dir DIR         default ./build beside this file
#   --id-prefix PREFIX       identifiers PREFIX and PREFIX.tools (default com.github.macvfx.vid2mos).
#                            Keep it the same from one version to the next: it is the receipt name
#                            (pkgutil --pkg-info PREFIX) a machine is checked against.
#   --tools-version X        version of the tools package
#   --sign                   sign and notarize with mac-release-kit (see above)
#   --skip-notarize          with --sign: sign only, for a local check
#   -h, --help
#
# Exit status: 0 built, 1 a check failed, 2 bad usage or a missing tool.

set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/vid2mos-hardened.sh"
TOOLS="batch-vid2mos.sh inspect-movies.sh prepare-client.sh size-survey.sh test-vid2mos.sh
type-survey.sh vid2mos-log-summary.sh vid2mos-test-runner.sh"

ONLY=""; OUT_DIR="$HERE/build"; ID_PREFIX="com.github.macvfx.vid2mos"; TOOLS_VERSION=""
SIGN=""; SKIP_NOTARIZE=""

die()   { printf 'build-pkgs: %s\n' "$1" >&2; exit "${2:-1}"; }
usage() { sed -n '2,/^# Exit status/s/^# \{0,1\}//p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --only)          ONLY="${2:-}"; shift 2 ;;
        --output-dir)    OUT_DIR="${2:-}"; shift 2 ;;
        --id-prefix)     ID_PREFIX="${2:-}"; shift 2 ;;
        --tools-version) TOOLS_VERSION="${2:-}"; shift 2 ;;
        --sign)          SIGN=1; shift ;;
        --skip-notarize) SKIP_NOTARIZE=1; shift ;;
        -h|--help)       usage; exit 0 ;;
        *)               usage >&2; die "unknown option: $1" 2 ;;
    esac
done

case "$ONLY" in ""|script|tools) ;; *) die "--only takes script or tools, not '$ONLY'" 2 ;; esac
case "$ID_PREFIX" in ""|*[!A-Za-z0-9.-]*|.*|*.) die "--id-prefix must be a reverse-DNS name like com.example.vid2mos" 2 ;; esac
[ -n "$OUT_DIR" ] || die "--output-dir needs a folder" 2
[ -z "$SKIP_NOTARIZE" ] || [ -n "$SIGN" ] || die "--skip-notarize only applies with --sign" 2
for tool in pkgbuild pkgutil lsbom ditto xattr shasum; do
    command -v "$tool" >/dev/null 2>&1 || die "$tool not found (this needs macOS)" 2
done

KIT_PKG=""
if [ -n "$SIGN" ]; then
    for kit in "${MAC_RELEASE_KIT:-}" "$HERE/../mac-release-kit"; do
        [ -n "$kit" ] && [ -x "$kit/scripts/build-sign-notarize-pkg.sh" ] && { KIT_PKG="$kit/scripts/build-sign-notarize-pkg.sh"; break; }
    done
    [ -n "$KIT_PKG" ] || die "--sign needs mac-release-kit: set MAC_RELEASE_KIT to its folder" 2
fi

# ------------------------------------------------------------------ versions and checks
[ -f "$SCRIPT" ] || die "vid2mos-hardened.sh not found beside this file ($HERE)"
VERSION=$(sed -n 's/^VERSION="\(.*\)"$/\1/p' "$SCRIPT" | head -1)
case "$VERSION" in ""|*[!0-9.]*) die "could not read a version from VERSION= in vid2mos-hardened.sh" ;; esac

for f in vid2mos-hardened.sh $TOOLS; do
    [ -f "$HERE/$f" ] || die "missing $f"
    bash -n "$HERE/$f" 2>/dev/null || die "$f has a syntax error (bash -n)"
done

in_git() { git -C "$HERE" rev-parse --is-inside-work-tree >/dev/null 2>&1; }
warn_dirty() {   # a package version only tells the truth about committed files
    in_git || return 0
    local dirty; dirty=$(cd "$HERE" && git status --porcelain -- "$@" 2>/dev/null)
    [ -z "$dirty" ] || printf 'build-pkgs: WARNING uncommitted changes, so this version does not identify them:\n%s\n' "$dirty" >&2
}

if [ -z "$TOOLS_VERSION" ]; then
    if in_git; then
        # shellcheck disable=SC2086
        n=$(cd "$HERE" && git rev-list --count HEAD -- vid2mos-hardened.sh $TOOLS 2>/dev/null)
        [ -n "$n" ] || die "could not count commits; pass --tools-version"
        TOOLS_VERSION="$VERSION.$n"
    else
        die "not a git checkout, so the tools version cannot be worked out; pass --tools-version" 2
    fi
fi
case "$TOOLS_VERSION" in *[!0-9.]*|.*|*.) die "--tools-version must be numbers and dots, like 1.4.3.1" 2 ;; esac

mkdir -p "$OUT_DIR" || die "cannot create $OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/vid2mos-pkg.XXXXXX")" || die "mktemp failed"
trap 'rm -rf "$WORK"' EXIT

# ------------------------------------------------------------------ build one package
# build NAME IDENTIFIER VERSION INSTALL_LOCATION FILE...
build() {
    local name="$1" id="$2" ver="$3" dest="$4"; shift 4
    local stage="$WORK/$name" pkg="$OUT_DIR/$name-$ver.pkg" f
    mkdir -p "$stage"; chmod 755 "$stage"
    for f in "$@"; do
        ditto --noextattr --norsrc "$HERE/$f" "$stage/$f" || die "copy failed: $f"
        chmod 755 "$stage/$f"
    done
    xattr -cr "$stage" 2>/dev/null
    find "$stage" \( -name '.DS_Store' -o -name '._*' \) -delete

    if [ -n "$SIGN" ]; then
        local extra=(); [ -n "$SKIP_NOTARIZE" ] && extra=(--skip-notarize)
        "$KIT_PKG" --payload "$stage" --install-location "$dest" --identifier "$id" \
            --version "$ver" --pkg-name "$name-$ver" --output-dir "$OUT_DIR" "${extra[@]}" \
            || die "mac-release-kit could not build $name-$ver.pkg"
    else
        rm -f "$pkg"
        pkgbuild --root "$stage" --install-location "$dest" --identifier "$id" --version "$ver" \
            --ownership recommended "$pkg" >/dev/null || die "pkgbuild failed for $name"
        (cd "$OUT_DIR" && shasum -a 256 "$(basename "$pkg")" > "$name-$ver.sha256.txt")
    fi
    [ -f "$pkg" ] || die "no package was written at $pkg"

    # Open what was built. Expect every staged file, mode 755, root:wheel; nothing more.
    # "._name" entries are how a package stream carries attributes, not files, and are skipped.
    local x="$WORK/x-$name"; rm -rf "$x"
    pkgutil --expand "$pkg" "$x" >/dev/null || die "cannot open $pkg"
    local bom; bom=$(lsbom "$x/Bom" | grep -v '/\._')
    local want got
    want=$(for f in "$@"; do printf './%s\n' "$f"; done | sort)
    got=$(printf '%s\n' "$bom" | awk -F'\t' '$2 ~ /^100/ {print $1}' | sort)
    [ "$want" = "$got" ] || die "$name: the package holds different files than were staged:
want:
$want
got:
$got"
    printf '%s\n' "$bom" | awk -F'\t' '$2 ~ /^100/ && ($2 != "100755" || $3 != "0/0") {bad=1; print "  " $1 " " $2 " " $3} END {exit bad}' >&2 \
        || die "$name: a file is not mode 755 owned by root:wheel"
    # "." is the install folder itself; installing gives it this mode, so it must stay 755.
    printf '%s\n' "$bom" | awk -F'\t' '$1 == "." {found=1; if ($2 != "40755" || $3 != "0/0") exit 1} END {exit !found}' \
        || die "$name: the install folder $dest would not be mode 755 owned by root:wheel"
    grep -q "identifier=\"$id\"" "$x/PackageInfo" && grep -q "version=\"$ver\"" "$x/PackageInfo" \
        || die "$name: identifier or version in the package is not $id $ver"

    printf 'Built %s\n  identifier %s, version %s, installs %s file(s) in %s\n' \
        "$pkg" "$id" "$ver" "$#" "$dest"
}

# ------------------------------------------------------------------ the two packages
if [ "$ONLY" != tools ]; then
    warn_dirty vid2mos-hardened.sh
    build vid2mos-hardened "$ID_PREFIX" "$VERSION" /Library/Scripts vid2mos-hardened.sh
fi
if [ "$ONLY" != script ]; then
    # shellcheck disable=SC2086
    warn_dirty vid2mos-hardened.sh $TOOLS
    # shellcheck disable=SC2086
    build vid2mos-tools "$ID_PREFIX.tools" "$TOOLS_VERSION" /Library/Scripts/vid2mos-tools vid2mos-hardened.sh $TOOLS
fi

cat <<EOF

Next: import into Munki (munkiimport <package>) or install on one machine
(sudo installer -pkg <package> -target /). Check a machine afterwards with
  sudo /Library/Scripts/vid2mos-hardened.sh --selftest
or the Versions card in P5 Preview Monitor. P5's preview script setting is not changed by a package.
EOF
exit 0
