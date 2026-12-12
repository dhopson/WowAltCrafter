#!/usr/bin/env bash
# Link the addon folder into WoW Forever's AddOns directory, so /reload picks up edits.
# Usage: scripts/install-addon.sh [path to _forever_]  (default: $WOW_FOREVER_DIR)
set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
game_dir=${1:-${WOW_FOREVER_DIR:?pass the _forever_ game folder or set WOW_FOREVER_DIR}}
addons_dir="$game_dir/Interface/AddOns"
target="$addons_dir/WowAltCrafter"
source_dir="$repo_dir/WowAltCrafter"

if [[ ! -d "$addons_dir" ]]; then
    echo "AddOns folder not found: $addons_dir" >&2
    exit 1
fi

if [[ -L "$target" ]]; then
    current=$(readlink "$target")
    if [[ "$current" == "$source_dir" ]]; then
        echo "Already linked: $target -> $source_dir"
        exit 0
    fi
    echo "$target already links to $current; remove it first if you want to relink." >&2
    exit 1
elif [[ -e "$target" ]]; then
    echo "$target exists and is not a link; move it aside first." >&2
    exit 1
fi

ln -s "$source_dir" "$target"
echo "Linked: $target -> $source_dir"
