# shellcheck shell=bash
# Runs Countermark, then writes the job summary and the comment text. It
# always ends with exit 0; gate.sh fails the job afterwards, so the report
# and comment are written either way.
set -uo pipefail
# shellcheck source=scripts/lib.sh
. "$GITHUB_ACTION_PATH/scripts/lib.sh"

work="${RUNNER_TEMP}/countermark-out"
mkdir -p "$work"
json="$work/countermark-results.json"
errlog="$work/stderr.log"
bin="$(posix "$CM_BIN")"

sample="${CM_SAMPLE:-auto}"
sampled=""
if [ "$sample" = auto ]; then
	case "${GITHUB_EVENT_NAME:-}" in
	pull_request | pull_request_target) sample=20 ;;
	*) sample=0 ;;
	esac
fi
case "$sample" in
'' | *[!0-9]*) fail "sample is \"${CM_SAMPLE}\". Use auto or a whole number." ;;
esac

args=(run --json --no-open --yes)
[ -n "${CM_CONFIG:-}" ] && args+=(--config "$CM_CONFIG")
if [ -n "${CM_GATE:-}" ]; then
	case "$CM_GATE" in
	*[!0-9]*) fail "gate is \"${CM_GATE}\". Use a whole number from 0 to 100." ;;
	esac
	args+=(--gate "$CM_GATE")
fi
if [ "$sample" -gt 0 ]; then
	args+=(--sample "$sample")
	sampled="$sample"
	echo "Asking a sample of up to $sample tests. Set sample: 0 to ask every test; full runs are best on the default branch or on a schedule."
fi
if [ -n "${CM_ARGS:-}" ]; then
	read -r -a extra <<<"$CM_ARGS"
	args+=("${extra[@]}")
fi

"$bin" "${args[@]}" >"$json" 2> >(tee "$errlog" >&2)
code=$?
wait
out exit-code "$code"

summary="$work/summary.md"
comment="$work/comment.md"

if [ "$code" -ne 0 ] && [ "$code" -ne 1 ]; then
	why="$(grep -v '^[[:space:]]*$' "$errlog" | head -n 3 | sed 's/\x1b\[[0-9;]*m//g' | tr '\n' ' ')"
	{
		echo "## Countermark didn't finish"
		echo
		echo "Exit code $code. ${why}"
		echo
		echo "See the job log for the full message."
	} >"$summary"
	cat "$summary" >>"$GITHUB_STEP_SUMMARY"
	{ echo "<!-- countermark -->"; cat "$summary"; } >"$comment"
	out comment-file "$comment"
	printf '::error title=Countermark::Countermark stopped with exit code %s. %s\n' "$code" "$why"
	exit 0
fi

jq -e . "$json" >/dev/null 2>&1 || {
	printf '::error title=Countermark::Countermark ran but its JSON output could not be read.\n'
	out exit-code 5
	exit 0
}

score="$(jq -r '.score' "$json")"
gate="$(jq -r '.gate' "$json")"
passed="$(jq -r '.gate_passed' "$json")"
out score "$score"
out gate "$gate"
out gate-passed "$passed"
for k in pass fail unclear errors skipped conflicts; do
	out "$k" "$(jq -r ".counts.$k // 0" "$json")"
done
out json "$(native "$json")"
# With run --repeat: how often the answers changed between runs.
if [ "$(jq -r '.consistency // empty | .flip_rate' "$json")" != "" ]; then
	out flip-rate "$(jq -r '.consistency.flip_rate' "$json")"
	out max-flip-rate "$(jq -r '.consistency.max_flip_rate // empty' "$json")"
fi

# The run just saved is the newest file in .countermark/runs.
run_file=""
for g in .countermark/runs/*.json; do
	[ -f "$g" ] || continue
	if [ -z "$run_file" ] || [ "$g" -nt "$run_file" ]; then
		run_file="$g"
	fi
done
run_id=""
if [ -n "$run_file" ]; then
	run_id="$(basename "$run_file" .json)"
	out run-file "$(native "$(cd "$(dirname "$run_file")" && pwd)/$(basename "$run_file")")"
	report="$work/countermark-report.html"
	if "$bin" report --run "$run_id" --format html --out "$report" >/dev/null 2>&1; then
		out report "$(native "$report")"
	fi
fi

diff=""
if [ -n "${CM_BASE_RUN:-}" ] && [ -n "$run_id" ] && [ "$CM_BASE_RUN" != "$run_id" ]; then
	diff="$("$bin" diff "$CM_BASE_RUN" "$run_id" --format md 2>/dev/null)" || diff=""
fi

result="at or above the gate of $gate"
[ "$passed" = true ] || result="below the gate of $gate"
{
	echo "## Countermark: $score"
	echo
	echo "Score $score, $result."
	echo
	echo "| Pass | Fail | Unclear | Errors | Skipped |"
	echo "|---:|---:|---:|---:|---:|"
	jq -r '"| \(.counts.pass // 0) | \(.counts.fail // 0) | \(.counts.unclear // 0) | \(.counts.errors // 0) | \(.counts.skipped // 0) |"' "$json"
	if [ "$(jq '.causes | length' "$json")" -gt 0 ]; then
		echo
		echo "**Top failure causes**"
		echo
		jq -r '.causes[:5][] | "- \(.text) (\(.count))"' "$json"
	fi
	if [ "$(jq -r '.consistency // empty | .repeat' "$json")" != "" ]; then
		echo
		jq -r '.consistency | "Asked \(.repeat) times each. **Right every time:** \(.right_every_time) of \(.asked). **Flip rate:** \(.flip_rate)%" + (if .max_flip_rate != null then " (allowed: \(.max_flip_rate)%)" else "" end) + "."' "$json"
		if [ "$(jq '.consistency.flips | length' "$json")" -gt 0 ]; then
			echo
			echo "| Different answers between runs | Each run's answer |"
			echo "|---|---|"
			jq -r '.consistency.flips[:10][] | "| \(.question | gsub("\\|"; "\\|")) | \(.answers | join(", ") | gsub("\\|"; "\\|")) |"' "$json"
			n="$(jq '.consistency.flips | length' "$json")"
			[ "$n" -gt 10 ] && echo && echo "And $((n - 10)) more in the report."
		fi
	fi
	echo
	echo "**Since the last run on ${CM_BASELINE_BRANCH:-the default branch}**"
	echo
	if [ -n "$diff" ]; then
		echo "$diff"
	else
		echo "No earlier run to compare with yet."
	fi
	if [ -n "$sampled" ]; then
		echo
		echo "This run asked a sample of up to $sampled tests."
	fi
	if [ "${CM_UPLOAD:-true}" = true ]; then
		echo
		echo "The HTML report and JSON results are in the countermark-report${CM_SUFFIX:-} artifact."
	fi
	# report.credit: false in countermark.yaml turns this off.
	if [ "$(jq -r 'if .credit == false then "off" else "on" end' "$json")" = on ]; then
		echo
		echo "<sub>Tested with [Countermark](https://countermark.sh)</sub>"
	fi
} >"$summary"
cat "$summary" >>"$GITHUB_STEP_SUMMARY"
{ echo "<!-- countermark -->"; cat "$summary"; } >"$comment"
out comment-file "$comment"
exit 0
