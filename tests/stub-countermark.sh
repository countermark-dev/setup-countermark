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
	# The score can pass the gate while --min-consistency fails the run.
	passed="${STUB_PASSED:-$passed}"
	cat <<JSON
{"score": ${STUB_SCORE:-80}, "gate": 75, "gate_passed": $passed,
 "counts": {"pass": 16, "fail": 3, "unclear": 1, "errors": 0, "skipped": 0, "conflicts": 0},
 "causes": [{"cause": "wrong-measure", "text": "Wrong measure: Sales Amount used for revenue", "count": 2},
            {"cause": "fiscal-calendar", "text": "Fiscal year read as calendar year", "count": 1}]
JSON
	# STUB_CREDIT=false is report.credit: false. STUB_OLD leaves the field
	# out, as countermark 0.1.1 and earlier do.
	[ -z "${STUB_OLD:-}" ] && echo ", \"credit\": ${STUB_CREDIT:-true}"
	# STUB_REPEAT is run --repeat; STUB_MAX is --min-consistency.
	if [ -n "${STUB_REPEAT:-}" ]; then
		max=""
		[ -n "${STUB_MAX:-}" ] && max=", \"max_flip_rate\": $STUB_MAX, \"passed\": false"
		cat <<JSON
, "repeat": $STUB_REPEAT, "consistency": {"repeat": $STUB_REPEAT, "asked": 20, "right_every_time": 15, "flipped": 2, "flip_rate": 10$max,
  "flips": [{"id": "t-0002", "question": "Revenue for Bikes in 2025?", "answers": ["\$4.2M", "\$3.9M", "\$4.2M"]},
            {"id": "t-0005", "question": "Units of a|b sold?", "answers": ["12", "14", "12"]}]}
JSON
	fi
	echo "}"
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
