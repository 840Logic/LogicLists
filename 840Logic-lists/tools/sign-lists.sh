#!/bin/bash
# sign-lists.sh - builds a signed list release in ./release, ready to upload to GitHub Releases.
#
# Usage:  tools/sign-lists.sh PRIVATE_KEY [VERSION]
#   PRIVATE_KEY  the offline key made by tools/new-signing-key.sh
#   VERSION      optional. Default: today's date plus a 2-digit serial, e.g. 2026120101.
#                The serial counts up past any lists-YYYYMMDDNN tag that already exists, so two
#                releases on the same day get ...01 and ...02. Versions are plain integers so the
#                updaters can refuse an older release (rollback protection) with a number compare.
#
# What it does:
#   1. lints every list (tools/lint-lists.sh) - stops on any error
#   2. checks the private key belongs to keys/dotfoil-lists.pub.pem - stops if not
#   3. copies lists/*.txt into release/, writes release/manifest.txt with the SHA-256 of each file
#   4. signs manifest.txt -> release/manifest.txt.sig (RSA PKCS#1 v1.5, SHA-256)
#   5. verifies the signature with the public key, exactly as the macOS updater will
#   6. prints the git tag and gh release commands to publish it
#
# Needs: openssl, shasum or sha256sum, git. Runs on macOS, Linux and Git Bash.

set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."

KEY="${1:-}"
[ -n "$KEY" ] || { echo "Usage: tools/sign-lists.sh PRIVATE_KEY [VERSION]" >&2; exit 1; }
[ -f "$KEY" ] || { echo "Private key not found: $KEY" >&2; exit 1; }
PUB="keys/dotfoil-lists.pub.pem"
[ -f "$PUB" ] || { echo "Missing $PUB - run tools/new-signing-key.sh first." >&2; exit 1; }

sha256() { if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | awk '{ print $1 }'; else sha256sum "$1" | awk '{ print $1 }'; fi; }

# 1. lint
tools/lint-lists.sh lists

# 2. key matches the committed public key
want="$(openssl pkey -pubin -in "$PUB" -outform DER | openssl dgst -sha256 | awk '{ print $NF }')"
have="$(openssl pkey -in "$KEY" -pubout -outform DER | openssl dgst -sha256 | awk '{ print $NF }')"
if [ "$want" != "$have" ]; then
    echo "REFUSED: $KEY does not match $PUB. Signing with it would make every kit reject the release." >&2
    exit 1
fi

# version
VERSION="${2:-}"
if [ -z "$VERSION" ]; then
    day="$(date -u +%Y%m%d)"
    last="$(git tag -l "lists-${day}*" 2>/dev/null | sed "s/^lists-${day}//" | grep -E '^[0-9]{2}$' | sort -n | tail -n 1 || true)"
    serial=$(( 10#${last:-0} + 1 ))
    VERSION="${day}$(printf '%02d' "$serial")"
fi
case "$VERSION" in *[!0-9]*|'') echo "VERSION must be digits only (e.g. 2026120101)" >&2; exit 1 ;; esac

# 3. release folder and manifest
rm -rf release
mkdir release
{
    echo "dotfoil-lists-manifest 1"
    echo "version $VERSION"
    echo "created $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    for f in lists/*.txt; do
        name="$(basename "$f")"
        cp "$f" "release/$name"
        echo "sha256 $(sha256 "release/$name") $name"
    done
} > release/manifest.txt

# 4. sign
openssl dgst -sha256 -sign "$KEY" -out release/manifest.txt.sig release/manifest.txt

# 5. verify the way the kits will
openssl dgst -sha256 -verify "$PUB" -signature release/manifest.txt.sig release/manifest.txt >/dev/null
echo
echo "Release $VERSION is signed and verified:"
ls -l release
echo
cat release/manifest.txt
echo
echo "Publish it (commit the list changes first):"
echo "  git tag lists-$VERSION"
echo "  git push origin lists-$VERSION"
echo "  gh release create lists-$VERSION release/* --title \"Lists $VERSION\" --notes \"<what changed>\""
echo "(or upload every file in release/ to a new release named lists-$VERSION on github.com)"
