#!/bin/bash
# Render frames of a scene with the software GPU (lavapipe) for visual QA.
# Usage: tools/qa/shot.sh res://path/Scene.tscn OUT_DIR [frames=60] [WxH=360x780] [extra godot args / -- user args]
# Frames are written as OUT_DIR/f00000NNN.png at a fixed 30 fps (deterministic time).
# Look at the last frame (and a few in between) with the Read tool.
SCENE=$1; OUT=$2; FRAMES=${3:-60}; RES=${4:-360x780}; shift 4 2>/dev/null
mkdir -p "$OUT"; rm -f "$OUT"/f*.png
export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json GALLIVM_PERF=no_aos_sampling
GODOT_TIMEOUT=${GODOT_TIMEOUT:-400} xvfb-run -a -s "-screen 0 1920x1080x24" /home/claude/game/tools/godot.sh \
  --rendering-driver vulkan --rendering-method mobile --resolution $RES \
  --write-movie "$OUT/f.png" --fixed-fps 30 --quit-after $FRAMES "$SCENE" "$@" 2>&1 | grep -vE "^\s*$" | grep -iE "error|warn|script|assert" | head -40
rm -f "$OUT/f.wav"
ls "$OUT" | tail -1
