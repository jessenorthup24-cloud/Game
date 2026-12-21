#!/bin/bash
# Export the Android data pack and run IT (not the project folder) to catch files the export leaves out.
# Usage: tools/qa/pck_run.sh OUT_DIR [frames=150] [scene, e.g. res://game/Main.tscn]
OUT=$1; FRAMES=${2:-150}; SCENE=$3
mkdir -p "$OUT"; rm -f "$OUT"/f*.png
GODOT_TIMEOUT=900 /home/claude/game/tools/godot.sh --headless --export-pack "Android" "$OUT/game.pck" >/dev/null 2>&1
export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json
(cd "$OUT" && timeout 500 xvfb-run -a -s "-screen 0 1920x1080x24" /home/claude/tools/godot --main-pack "$OUT/game.pck" \
  --rendering-driver vulkan --rendering-method mobile --resolution 360x780 --write-movie "$OUT/f.png" \
  --fixed-fps 30 --quit-after $FRAMES $SCENE 2>&1 | grep -iE "error|script" | grep -v "leaked\|still in use" | head -20)
ls "$OUT" | grep png | tail -1
