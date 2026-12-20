#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
ref=${1:?usage: prepare-vice.sh <upstream git revision>}
revision=$(git rev-parse --verify "$ref^{commit}")
git cat-file -e "$revision:vice/configure.ac"
test -f src/revice/integration/vice/apply-wiring.sh || {
    echo "Run git submodule update --init" >&2
    exit 1
}

mkdir -p .cache
dest=$(mktemp -d ".cache/vice-${revision:0:10}.XXXXXX")
echo "[1/3] Exporting $revision to $dest"
git archive "$revision:vice" | tar -x -C "$dest"
echo "[2/3] Adding revice $(git -C src/revice rev-parse --short HEAD)"
mkdir "$dest/src/revice"
git -C src/revice archive HEAD | tar -x -C "$dest/src/revice"
cp Dockerfile .dockerignore "$dest/"
echo "[3/3] Applying revice patches"
(cd "$dest" && src/revice/integration/vice/apply-wiring.sh)
if [[ -n ${GITHUB_OUTPUT:-} ]]; then
    echo "context=$dest" >> "$GITHUB_OUTPUT"
fi
echo "docker build -t asid-vice:candidate $dest"
