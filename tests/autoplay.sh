#!/bin/bash
# Plays a whole run (see tests/autoplay.gd) and fails if it gets stuck, hits the turn limit, or
# the engine logs any script error along the way.
#   tests/autoplay.sh [--headed] [--speed=N] [--start=hunters|herders|builders] [seed] [max_turns]
# Headless by default (as fast as possible); --headed plays in a window at normal speed, or at
# --speed=N times that. GODOT overrides the engine binary.
GODOT="${GODOT:-/Users/bli/Downloads/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/.." || exit 1
MODE=(--headless)
EXTRA=()
POS=()
for arg in "$@"; do
	case "$arg" in
		--headed) MODE=() ;;
		--speed=*|--start=*|--verbose|--save=*|--stats) EXTRA+=("$arg") ;;
		*) POS+=("$arg") ;;
	esac
done
LOG="$(mktemp -t autoplay)"
"$GODOT" "${MODE[@]}" --fixed-fps 60 --path . res://tests/autoplay.tscn -- \
	--seed="${POS[0]:-1}" --max-turns="${POS[1]:-150}" "${EXTRA[@]}" 2>&1 | tee "$LOG"
CODE=${PIPESTATUS[0]}
ERRORS=$(grep -cE "SCRIPT ERROR|^ERROR:" "$LOG")
rm -f "$LOG"
if [ "$ERRORS" -gt 0 ]; then
	echo "autoplay: FAILED, $ERRORS engine error(s) logged"
	exit 1
fi
if [ "$CODE" != "0" ]; then
	echo "autoplay: FAILED (exit $CODE)"
	exit "$CODE"
fi
echo "autoplay: passed"

