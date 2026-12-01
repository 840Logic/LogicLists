#!/bin/bash
# new-signing-key.sh - creates the RSA-3072 key that signs list releases, plus the two public-key
# files the kit updaters need.
#
# Usage:
#   tools/new-signing-key.sh [PRIVATE_KEY_PATH]
#       default PRIVATE_KEY_PATH: ~/dotfoil-signing/dotfoil-lists.key
#       writes  keys/dotfoil-lists.pub.pem   (macOS updater, openssl)
#               keys/dotfoil-lists.pub.xml   (Windows updater, .NET RSA)
#   tools/new-signing-key.sh --export-only PUBLIC_KEY.pem
#       re-creates keys/dotfoil-lists.pub.pem + .xml from an existing public key
#
# The PRIVATE key never goes into any repository. This script refuses to write it inside a git
# working tree. Back it up offline (password manager attachment or encrypted USB). If it is lost,
# make a new one and ship the new public key in the next kit build; old kits will then refuse new
# list releases until they are rebuilt, which is the safe failure.
#
# Needs: openssl (macOS LibreSSL is fine), perl, base64. Runs on macOS, Linux and Git Bash.

set -euo pipefail
export LC_ALL=C

OUT_DIR="keys"
PUB_PEM="$OUT_DIR/dotfoil-lists.pub.pem"
PUB_XML="$OUT_DIR/dotfoil-lists.pub.xml"

hex_to_b64() {  # hex string -> base64, no newlines
    perl -e 'print pack("H*", $ARGV[0])' "$1" | base64 | tr -d '\n'
}

export_xml() {  # public pem -> .NET RSAKeyValue XML on stdout
    local pem="$1" mod exp
    mod="$(openssl rsa -pubin -in "$pem" -noout -modulus | sed 's/^Modulus=//')"
    exp="$(openssl rsa -pubin -in "$pem" -noout -text | awk '/^Exponent:/ { e = $2 } END { print e }')"
    [ -n "$mod" ] && [ -n "$exp" ] || { echo "Could not read the public key $pem" >&2; return 1; }
    exp="$(printf '%x' "$exp")"
    [ $(( ${#exp} % 2 )) -eq 0 ] || exp="0$exp"
    printf '<RSAKeyValue><Modulus>%s</Modulus><Exponent>%s</Exponent></RSAKeyValue>\n' "$(hex_to_b64 "$mod")" "$(hex_to_b64 "$exp")"
}

mkdir -p "$OUT_DIR"

if [ "${1:-}" = "--export-only" ]; then
    src="${2:?give the public key .pem to export}"
    [ "$src" -ef "$PUB_PEM" ] 2>/dev/null || cp "$src" "$PUB_PEM"
    export_xml "$PUB_PEM" > "$PUB_XML"
    echo "Wrote $PUB_PEM and $PUB_XML"
    exit 0
fi

KEY="${1:-$HOME/dotfoil-signing/dotfoil-lists.key}"
KEY_DIR="$(dirname "$KEY")"
mkdir -p "$KEY_DIR"
if git -C "$KEY_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "REFUSED: $KEY_DIR is inside a git repository. Keep the private key outside every repo." >&2
    exit 1
fi
if [ -e "$KEY" ]; then
    echo "REFUSED: $KEY already exists. Delete or move it first if you really want a new key." >&2
    exit 1
fi

umask 077
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out "$KEY"
chmod 600 "$KEY"
openssl pkey -in "$KEY" -pubout -out "$PUB_PEM"
export_xml "$PUB_PEM" > "$PUB_XML"
chmod 644 "$PUB_PEM" "$PUB_XML"

fp="$(openssl pkey -pubin -in "$PUB_PEM" -outform DER | openssl dgst -sha256 | awk '{ print $NF }')"
echo
echo "Private key : $KEY   (back this up offline - it is the only copy)"
echo "Public keys : $PUB_PEM, $PUB_XML"
echo "Fingerprint : $fp"
echo
echo "Next: copy both public-key files into dotfoil-tools/keys/ as well, and commit them in both repos."
