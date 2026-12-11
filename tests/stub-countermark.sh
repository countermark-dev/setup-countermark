#!/usr/bin/env bash
# A fake countermark for the action's tests. It records its arguments in
# $STUB_ARGS, prints JSON for `run`, and exits with $STUB_EXIT.
[ -n "${STUB_ARGS:-}" ] && echo "$*" >>"$STUB_ARGS"
case "$1" in
run)
	mkdir -p .countermark/runs
	echo '{"id":"x"}' >.countermark/runs/20261211-100000.000.json
	if [ "${STUB_EXIT:-0}" -ge 2 ]; then
		echo "Can't read the config" >&2
		echo "environment variable AGENT_TOKEN isn't set" >&2
		exit "$STUB_EXIT"
	fi
	echo "-> This run asks 20 questions." >&2
	passed=false
	[ "${STUB_EXIT:-0}" = 0 ] && passed=true
	cat <<JSON
{"score": ${STUB_SCORE:-80}, "gate": 75, "gate_passed": $passed,
 "counts": {"pass": 16, "fail": 3, "unclear": 1, "errors": 0, "skipped": 0, "conflicts": 0},
 "causes": [{"cause": "wrong-measure", "text": "Wrong measure: Sales Amount used for revenue", "count": 2},
            {"cause": "fiscal-calendar", "text": "Fiscal year read as calendar year", "count": 1}]}
JSON
	exit "${STUB_EXIT:-0}"
	;;
report)
	shift
	while [ $# -gt 0 ]; do
		[ "$1" = --out ] && echo "<html></html>" >"$2"
		shift
	done
	;;
diff) echo "**Countermark: 70 → 80** (+10 since the last run)" ;;
esac
