#!/bin/bash
# Save a picture of every screen (see tour.gd). Usage: OUT=/tmp/tour [ONLY=map,stamp] tools/qa/tour.sh [WxH=405x877]
export OUT=${OUT:-/tmp/tour} VK_ICD_FILENAMES=${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}
GODOT=${GODOT:-/home/claude/tools/godot}
cd "$(dirname "$0")/../.." && timeout ${GODOT_TIMEOUT:-1500} xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --path . \
  --rendering-driver vulkan --rendering-method mobile --audio-driver Dummy --resolution ${1:-405x877} --fixed-fps 30 \
  res://tools/qa/Tour.tscn 2>&1 | grep -E '\[tour\]|ERROR|WARN|at: ' | grep -v 'leaked\|still in use\|cleanup\|clear (core'
