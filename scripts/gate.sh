# shellcheck shell=bash
# Fails the job when Countermark failed or the score is below the gate.
set -uo pipefail
# shellcheck source=scripts/lib.sh
. "$GITHUB_ACTION_PATH/scripts/lib.sh"

case "${CM_EXIT:-}" in
0) echo "Score $CM_SCORE, at or above the gate of $CM_GATE." ;;
1) fail "Score $CM_SCORE is below the gate of $CM_GATE." ;;
'') fail "Countermark didn't run. See the steps above." ;;
*) exit "$CM_EXIT" ;;
esac
