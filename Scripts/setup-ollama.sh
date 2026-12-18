#!/bin/bash
set -euo pipefail
umask 077

version=0.40.24
checksum=c80e7b0e96d5ba001f5c3a46c4d9eab36274c8a108c1523d093f68d0550a8eb1
tools="$HOME/Library/Application Support/Nimblurt/Tools"
source_archive=""

usage() {
    printf 'Usage: %s [--archive /path/to/ollama-darwin.tgz]\n' "$0"
    printf 'Set up Ollama %s for Nimblurt only. No models are downloaded.\n' "$version"
}
if [[ $# == 2 && $1 == --archive ]]; then
    source_archive=$2
    [[ -f "$source_archive" ]] || { printf 'Archive not found.\n' >&2; exit 1; }
elif [[ $# == 1 && ($1 == --help || $1 == -h) ]]; then
    usage
    exit 0
elif [[ $# != 0 ]]; then
    usage >&2
    exit 2
fi

if [[ $(uname -s) != Darwin || $EUID == 0 ]]; then
    printf 'Run this script as your usual macOS account without sudo.\n' >&2
    exit 1
fi

for candidate in "$tools/ollama/ollama" /Applications/Ollama.app/Contents/Resources/ollama \
    /opt/homebrew/bin/ollama /usr/local/bin/ollama; do
    if [[ -f "$candidate" && -x "$candidate" ]]; then
        printf 'Nimblurt can already use %s\n' "$candidate"
        exit 0
    fi
done
if [[ -e "$tools/ollama" || -L "$tools/ollama" ]]; then
    printf 'Existing installation left untouched. Check %s/ollama\n' "$tools" >&2
    exit 1
fi

mkdir -p "$tools"
stage=$(mktemp -d "$tools/.setup-ollama.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
archive="$stage/ollama-darwin.tgz"
if [[ -n "$source_archive" ]]; then
    cp "$source_archive" "$archive"
else
    curl --fail --location --show-error --retry 3 --proto '=https' --proto-redir '=https' \
        "https://github.com/ollama/ollama/releases/download/v$version/ollama-darwin.tgz" \
        --output "$archive"
fi

digest=$(shasum -a 256 "$archive")
if [[ ${digest%% *} != "$checksum" ]]; then
    printf 'Checksum mismatch. Ollama was not installed.\n' >&2
    exit 1
fi

mkdir "$stage/ollama"
tar -xzf "$archive" -C "$stage/ollama"
if [[ ! -x "$stage/ollama/ollama" ]]; then
    printf 'The archive is missing the Ollama executable.\n' >&2
    exit 1
fi
mv -n "$stage/ollama" "$tools/"
if [[ -e "$stage/ollama" ]]; then
    printf 'An existing installation appeared during setup. It was left untouched.\n' >&2
    exit 1
fi
printf 'Installed Ollama %s at %s/ollama/ollama\n' "$version" "$tools"
