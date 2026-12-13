# shellcheck shell=bash
# Fails the job when Countermark failed, the score is below the gate, or
# with run --min-consistency, the flip rate is above the one allowed.
set -uo pipefail
# shellcheck source=scripts/lib.sh
. "$GITHUB_ACTION_PATH/scripts/lib.sh"

case "${CM_EXIT:-}" in
0) echo "Score $CM_SCORE, at or above the gate of $CM_GATE." ;;
1)
	if [ "${CM_GATE_PASSED:-}" = true ] && [ -n "${CM_MAX_FLIP_RATE:-}" ]; then
		fail "Flip rate $CM_FLIP_RATE% is above the $CM_MAX_FLIP_RATE% allowed: answers changed between runs."
	fi
	fail "Score $CM_SCORE is below the gate of $CM_GATE."
	;;
'') fail "Countermark didn't run. See the steps above." ;;
*) exit "$CM_EXIT" ;;
esac
