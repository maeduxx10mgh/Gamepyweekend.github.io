#!/bin/bash
# Lists .gd and .tscn files that are new or changed since the last time this ran,
# and asks Claude to run the godot-checker agent on them.
cd "$(dirname "$0")/../.." || exit 0
STATE=".claude/.godot-files.state"
NEW=$(mktemp)

find . -path ./.godot -prune -o \( -name "*.gd" -o -name "*.tscn" \) -type f -print \
  | sort | while read -r f; do echo "$(shasum "$f" | cut -d' ' -f1) $f"; done > "$NEW"

if [ ! -f "$STATE" ]; then
  mv "$NEW" "$STATE"   # first run: remember the current files, report nothing
  exit 0
fi

CHANGED=$(comm -13 "$STATE" "$NEW" | cut -d' ' -f2- | sed 's|^\./||')
mv "$NEW" "$STATE"

if [ -n "$CHANGED" ]; then
  echo "New or changed Godot files since the last check:"
  echo "$CHANGED" | sed 's/^/  - /'
  echo "Before answering, run the godot-checker agent on these files, then tell the user what it found and every change it made."
fi
exit 0
