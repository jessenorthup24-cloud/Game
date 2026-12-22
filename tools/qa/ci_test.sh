#!/bin/bash
# ci_test.sh <tag> <TestScene> <fps> <seconds> <"ALL ..." pass line> [lines to show, regex]
# Runs one headless test. It passes only if the pass line is printed.
# A test that FAILS or TIMES OUT is never rerun. Only a crash of the engine itself (killed by a signal,
# no verdict printed) gets another go, twice at most: Godot 4.5's audio thread can read a bus-details
# struct that AudioServer::update() frees two frames later. That is ~33 ms at 60 fps but only ~3 ms
# at the ~550 fps these tests run at, so about 1 run in 25 dies there.
tag=$1; scene=$2; fps=$3; secs=$4; pass=$5; show=${6:-"^\[$tag\] (ALL|FAIL)"}
log="${tag}_test.log"
godot=${GODOT:-./godot}
for try in 1 2 3; do
	timeout "$secs" "$godot" --headless --path . --fixed-fps "$fps" "res://gameplay/tests/$scene.tscn" > "$log" 2>&1
	code=$?
	grep -E "$show" "$log"
	grep -qF "[$tag] $pass" "$log" && exit 0
	if grep -qE "^\[$tag\] FAIL" "$log" || [ $code -lt 128 ]; then
		echo "$scene did not pass (exit $code)"; tail -5 "$log"; exit 1
	fi
	echo "::warning::$scene: the engine crashed (exit $code), try $try of 3"
	grep -A14 handle_crash "$log"; tail -3 "$log"
done
exit 1
