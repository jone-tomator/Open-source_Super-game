#!/usr/bin/env bash
# Builds the versions that players download: the game, its server with .NET inside, and every rule as readable files.
#   GODOT=$(tools/get-godot.sh --templates) tools/package.sh 0.1.0
# The result is in artifacts/package.
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:?usage: tools/package.sh <version> [windows] [linux]}
shift
[ $# -gt 0 ] || set -- windows linux
home=${PROJECT_URL:-https://github.com}
dotnet_folder=$(dotnet --list-runtimes | sed -nE 's/^Microsoft\.NETCore\.App .*\[(.*)[\\/]shared[\\/].*/\1/p' | tail -n 1)
output=$PWD/artifacts/package
rm -rf "$output"

"$GODOT" --headless --path clients/godot --import >/dev/null 2>&1 || true

for system in "$@"; do
  case $system in
    windows) runtime=win-x64; preset=Windows; program=SuperGame.exe ;;
    linux) runtime=linux-x64; preset=Linux; program=SuperGame.x86_64 ;;
    *) echo "Unknown system: $system"; exit 1 ;;
  esac
  folder=$output/SuperGame-$version-$system
  mkdir -p "$folder/licenses"

  "$GODOT" --headless --path clients/godot --export-release "$preset" "$folder/$program"
  [ -s "$folder/$program" ] || { echo "Godot did not produce $program"; exit 1; }
  dotnet publish server -c Release -r "$runtime" --self-contained -p:Version="$version" -p:DebugType=none --nologo -v q -o "$folder/server"

  # The content stays readable and changeable. The code of the modules is already compiled in the server.
  cp -r modules profiles "$folder/"
  find "$folder/modules" -name code -type d -prune -exec rm -rf {} +
  find "$folder/modules" -name '*.csproj' -delete

  cp LICENSE "$folder/LICENSE.txt"
  cp NOTICE.md "$folder/licenses/NOTICE.md"
  cp "$dotnet_folder/LICENSE.txt" "$folder/licenses/dotnet-LICENSE.txt"
  cp "$dotnet_folder/ThirdPartyNotices.txt" "$folder/licenses/dotnet-ThirdPartyNotices.txt"
  sed -e "s|{program}|$program|g" -e "s|{version}|$version|g" -e "s|{home}|$home|g" tools/README.txt > "$folder/README.txt"

  if [ "$system" = windows ]; then
    (cd "$output" && zip -qr "SuperGame-$version-$system.zip" "SuperGame-$version-$system")
  else
    chmod +x "$folder/$program" "$folder/server/SuperGame.Server"
    tar -C "$output" -czf "$output/SuperGame-$version-$system.tar.gz" "SuperGame-$version-$system"
  fi
done
ls -lh "$output"
