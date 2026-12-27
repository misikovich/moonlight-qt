#!/usr/bin/env bash
# One isolated runner per dependency chain. Keep the final /usr/local prefix
# in pkg-config files while staging only the files we want to transfer.
set -euo pipefail
root=$PWD
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

checkout() {
    local repo=$1 ref=$2
    echo "::group::Build $repo at $ref"
    cd "$root"
    git init -q "${repo##*/}"
    cd "${repo##*/}"
    git remote add origin "https://github.com/$repo.git"
    git fetch --depth=1 origin "$ref"
    git checkout -q --detach FETCH_HEAD
    if [[ ${3:-} == recursive ]]; then
        git submodule update --init --recursive --depth 1
    fi
}

# Subsequent libraries in this chain link against the previous ones.
publish() {
    echo '::endgroup::'
    sudo cp -a "$STAGE/usr/local/." /usr/local/
    sudo ldconfig
}

case $1 in
    sdl|video|graphics|openssl)
        # shellcheck source=/dev/null
        source "$root/scripts/ci/$1.sh" ;;
    *) exit 1 ;;
esac
echo '::endgroup::'
tar -C "$STAGE/usr/local" -cf "$root/$1.tar" .
