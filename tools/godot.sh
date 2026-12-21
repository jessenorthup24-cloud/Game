#!/bin/bash
# Serialized Godot launcher. ALL agents must run Godot through this script:
# it takes an exclusive lock so parallel imports never corrupt .godot/.
# Usage: tools/godot.sh [godot args...]   (project path is added for you)
exec flock /tmp/godot.lock timeout ${GODOT_TIMEOUT:-600} /home/claude/tools/godot --path /home/claude/game "$@"
