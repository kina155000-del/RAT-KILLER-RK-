#!/usr/bin/env bash
set -euo pipefail
# Use the same Godot CI image/version as Motor de Peleas.
godot --version
godot --version | grep -q "^$GODOT_VERSION\\.stable"
source_dir="/root/.local/share/godot/export_templates/$GODOT_VERSION.stable"
target_dir="$HOME/.local/share/godot/export_templates/$GODOT_VERSION.stable"
if [[ ! -d "$target_dir" ]]; then
  mkdir -p "$(dirname "$target_dir")"
  cp -r "$source_dir" "$target_dir"
fi
test -s "$target_dir/linux_release.x86_64"
test -s "$target_dir/windows_release_x86_64.exe"
mkdir -p build logs
touch build/.gdignore logs/.gdignore
