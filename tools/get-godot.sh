#!/usr/bin/env bash
# Downloads the version of Godot used by this project for Linux, checks it, and prints its path.
#   tools/get-godot.sh              the editor, enough to run the tests
#   tools/get-godot.sh --templates  also what is needed to build the downloadable versions
set -euo pipefail
version=4.7.2
cd "$(dirname "$0")/.."
folder=artifacts/godot
mkdir -p "$folder"

get() {
  [ -f "$folder/$1" ] || curl --fail --silent --show-error --location --retry 3 --output "$folder/$1" \
    "https://github.com/godotengine/godot/releases/download/$version-stable/$1"
}

program=Godot_v$version-stable_linux.x86_64
get SHA512-SUMS.txt
get "$program.zip"
files=("$program.zip")
if [ "${1:-}" = "--templates" ]; then
  get "Godot_v$version-stable_export_templates.tpz"
  files+=("Godot_v$version-stable_export_templates.tpz")
fi
for file in "${files[@]}"; do (cd "$folder" && grep " $file\$" SHA512-SUMS.txt | sha512sum --check --quiet >&2); done

unzip -qo "$folder/$program.zip" -d "$folder"
if [ "${1:-}" = "--templates" ]; then
  place="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$version.stable"
  mkdir -p "$place"
  unzip -qoj "$folder/Godot_v$version-stable_export_templates.tpz" "templates/windows_release_x86_64.exe" "templates/linux_release.x86_64" "templates/version.txt" -d "$place"
fi
echo "$PWD/$folder/$program"
