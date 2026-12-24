#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
dest=.cache/vice
if [[ ! -f upstream/vice/configure.ac || ! -f src/revice/integration/vice/apply-wiring.sh ]]; then
    echo "Run git submodule update --init --recursive" >&2
    exit 1
fi
if [[ -e $dest ]]; then
    echo "Move or remove $dest before preparing a new tree" >&2
    exit 1
fi

mkdir -p .cache
tmp=$(mktemp -d .cache/prepare.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
echo "[1/3] Copying upstream VICE"
cp -R upstream/vice "$tmp/"
echo "[2/3] Adding revice"
mkdir "$tmp/vice/src/revice"
cp -R src/revice/{integration,libs} "$tmp/vice/src/revice/"
echo "[3/3] Applying revice patches"
(cd "$tmp/vice" && src/revice/integration/vice/apply-wiring.sh)
mv -T "$tmp/vice" "$dest"
echo "Prepared $dest"
