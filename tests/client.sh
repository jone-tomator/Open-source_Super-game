#!/usr/bin/env bash
# Plays every branch in the Godot client, without a screen, and fails at the first error message.
#   GODOT=/path/to/godot tests/client.sh    the client of this folder, after "dotnet build" (Godot may also be in the PATH)
#   GAME=/path/to/SuperGame tests/client.sh a downloadable version made by tools/package.sh
set -uo pipefail
cd "$(dirname "$0")/.."
log=$(mktemp)
trap 'rm -f "$log"' EXIT

if [ -n "${GAME:-}" ]; then
  play=("$GAME" --headless)
else
  play=("${GODOT:-godot}" --headless --path clients/godot)
  "${play[@]}" --import 2>&1 | tee "$log"
fi
"${play[@]}" -- --pictures "$PWD/tests/client" --lang en 2>&1 | tee -a "$log"

if grep -E "ERROR|WARNING|\[server\]" "$log" | grep -v "leaked" >/dev/null; then
  echo; echo "The client complained: see the messages above."; exit 1
fi
wanted=$(grep -c '"file"' tests/client/pictures.json)
played=$(grep -cFxf <(sed -nE 's/.*"file": "([^"]+)".*/\1/p' tests/client/pictures.json) <(tr -d '\r' < "$log"))
if [ "$wanted" != "$played" ]; then echo; echo "Only $played scenes out of $wanted were played."; exit 1; fi
echo; echo "$played scenes played, no error."
