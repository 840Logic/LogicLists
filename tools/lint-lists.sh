#!/bin/bash
# lint-lists.sh - checks every list in lists/ before it is signed or merged.
#
# Usage:  tools/lint-lists.sh [lists-dir]        (default: ./lists)
# Exit:   0 = all lists are valid, 1 = at least one error (details printed)
#
# Rules (the same ones written at the top of each list):
#   - one entry per line:  [review:][win:|mac:]Name|pattern
#   - pattern must be a valid extended regex (macOS grep -E and PowerShell both read it)
#   - forbidden constructs:  \b \d \w \s (?i) and any (?...) group  - grep -E does not support them
#   - a pattern must NOT match an empty string. "a?" or "x|" would match every file and folder on
#     the machine, and everything a no-prefix line matches is offered for removal.
#   - names must be unique per platform (a mac: line may reuse a name, it is the macOS variant)
#
# Runs on macOS (bash 3.2), Linux and Git Bash. No dependencies beyond grep, sed, awk.

set -u
export LC_ALL=C

DIR="${1:-lists}"
if [ ! -d "$DIR" ]; then echo "No lists folder: $DIR" >&2; exit 1; fi

errors=0
files=0
for f in "$DIR"/*.txt; do
    [ -f "$f" ] || continue
    files=$((files + 1))
    if grep -q $'\r' "$f"; then
        echo "$f: has Windows (CRLF) line endings - save it with LF endings"
        errors=$((errors + 1))
    fi
    n=0
    seen=""
    while IFS= read -r raw || [ -n "$raw" ]; do
        n=$((n + 1))
        line="$(printf '%s' "$raw" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
        case "$line" in ''|'#'*) continue ;; esac
        plat="all"
        while :; do
            case "$line" in
                review:*) line="${line#review:}" ;;
                win:*)    plat="win"; line="${line#win:}" ;;
                mac:*)    plat="mac"; line="${line#mac:}" ;;
                *) break ;;
            esac
        done
        case "$line" in
            *'|'*) ;;
            *) echo "$f:$n: no '|' - expected Name|pattern"; errors=$((errors + 1)); continue ;;
        esac
        name="${line%%|*}"; rx="${line#*|}"
        if [ -z "$name" ] || [ -z "$rx" ]; then
            echo "$f:$n: empty name or empty pattern"; errors=$((errors + 1)); continue
        fi
        case "$name" in *:*) echo "$f:$n: unknown prefix or ':' in the name '$name' (valid prefixes: review: win: mac:)"; errors=$((errors + 1)); continue ;; esac
        if printf '%s' "$rx" | grep -Eq '\\[bdwsBDWS]|\(\?'; then
            echo "$f:$n: '$name' uses \\b \\d \\w \\s or a (?...) group - not supported by macOS grep -E"
            errors=$((errors + 1)); continue
        fi
        printf 'x' | grep -Eqi -- "$rx" 2>/dev/null
        if [ $? -eq 2 ]; then
            echo "$f:$n: '$name' pattern is not a valid extended regex: $rx"
            errors=$((errors + 1)); continue
        fi
        if printf '' | grep -Eqi -- "$rx" 2>/dev/null || printf '\n' | grep -Eqi -- "$rx" 2>/dev/null; then
            echo "$f:$n: '$name' pattern matches an EMPTY string, so it would match everything: $rx"
            errors=$((errors + 1)); continue
        fi
        key="$plat|$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')"
        case "$seen" in *"<$key>"*)
            echo "$f:$n: duplicate name '$name' for platform '$plat'"
            errors=$((errors + 1)) ;;
        esac
        seen="$seen<$key>"
    done < "$f"
done

if [ "$files" -eq 0 ]; then echo "No .txt lists found in $DIR" >&2; exit 1; fi
if [ "$errors" -gt 0 ]; then echo "LINT FAILED: $errors problem(s) in $files list(s)."; exit 1; fi
echo "Lint passed: $files list(s) checked."
exit 0
