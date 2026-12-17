#!/bin/sh
# Builds the server and starts the game. Needs the .NET SDK (8 or later) and Godot 4.7 or later, standard version.
# Everything after play.sh goes to the game, for example:  ./play.sh --play neon --set guests.max=60
set -e
cd "$(dirname "$0")"

if ! command -v dotnet >/dev/null; then
  echo "The .NET SDK is missing: https://dotnet.microsoft.com/download"
  exit 1
fi
dotnet build -c Release --nologo -v q

if [ -z "$GODOT" ]; then
  GODOT=$(command -v godot || command -v godot4 || ls "$PWD"/Godot_v4* ../Godot_v4* /Applications/Godot.app/Contents/MacOS/Godot 2>/dev/null | head -n 1 || true)
fi
if [ -z "$GODOT" ]; then
  echo "Godot was not found. Download the standard version from https://godotengine.org/download"
  echo "and put it in this folder, or write its path in the GODOT environment variable."
  exit 1
fi
[ -d clients/godot/.godot ] || "$GODOT" --headless --path clients/godot --import >/dev/null 2>&1
exec "$GODOT" --path clients/godot -- "$@"
