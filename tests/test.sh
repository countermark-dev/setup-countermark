#!/usr/bin/env bash
# Tests the action's scripts with a stub countermark binary. Runs on Linux,
# macOS and Windows (Git Bash). Usage: bash tests/test.sh
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
command -v jq >/dev/null 2>&1 || { echo "These tests need jq, which GitHub-hosted runners have."; exit 2; }
export GITHUB_ACTION_PATH="$root"
fails=0
t=""

base="$(mktemp -d)"
trap '[ -n "${KEEP:-}" ] || rm -rf "$base"' EXIT

# A value that must never show up in any output.
export CM_TEST_SECRET="canary-$RANDOM-$RANDOM-do-not-print"

setup() {
	t="$1"
	work="$base/$t"
	mkdir -p "$work/tmp" "$work/tool" "$work/repo"
	export RUNNER_OS=Linux RUNNER_ARCH=X64 RUNNER_TEMP="$work/tmp" RUNNER_TOOL_CACHE="$work/tool"
	export GITHUB_OUTPUT="$work/output" GITHUB_PATH="$work/path" GITHUB_STEP_SUMMARY="$work/summary"
	export GITHUB_EVENT_NAME=push GITHUB_REF=refs/heads/main
	: >"$GITHUB_OUTPUT"
	: >"$GITHUB_PATH"
	: >"$GITHUB_STEP_SUMMARY"
	log="$work/log"
	: >"$log"
}

check() { # check <description> <command...>
	if ! "${@:2}"; then
		echo "FAIL [$t] $1"
		fails=$((fails + 1))
	fi
}

output() { grep "^$1=" "$GITHUB_OUTPUT" | tail -n 1 | cut -d= -f2-; }

# stub copies the fake countermark: it records its arguments, prints JSON
# for `run` and exits with STUB_EXIT.
stub() {
	cp "$root/tests/stub-countermark.sh" "$1"
	chmod +x "$1"
}

# A fake release: one archive with the stub in it, and checksums.txt.
release() {
	rel="$work/release"
	mkdir -p "$rel/pkg"
	stub "$rel/pkg/countermark"
	tar -czf "$rel/countermark_0.1.0-SNAPSHOT-abc_linux_amd64.tar.gz" -C "$rel/pkg" countermark
	(cd "$rel" && { sha256sum countermark_*.tar.gz 2>/dev/null || shasum -a 256 countermark_*.tar.gz; } >checksums.txt)
}

install() {
	CM_VERSION="" CM_ARCHIVE_DIR="$rel" CM_VERIFY="${VERIFY:-auto}" CM_RELEASE_URL=x bash "$root/scripts/fetch.sh" >>"$log" 2>&1 || return 1
	CM_CACHED="" CM_VERIFY="${VERIFY:-auto}" CM_FILES="$(output files)" CM_ARCHIVE="$(output archive)" \
		CM_INSTALL_DIR="$(output install-dir)" CM_VERSION="$(output version)" bash "$root/scripts/install.sh" >>"$log" 2>&1
}

runit() {
	(cd "$work/repo" && CM_BIN="$(output path)" CM_CONFIG="" CM_GATE="${GATE:-}" CM_SAMPLE="${SAMPLE:-auto}" CM_ARGS="${ARGS:-}" \
		CM_BASE_RUN="${BASE:-}" CM_BASELINE_BRANCH=main CM_SUFFIX="${SUFFIX:-}" CM_UPLOAD="${UPLOAD:-true}" STUB_ARGS="$work/args" bash "$root/scripts/run.sh" >>"$log" 2>&1)
}

gate() {
	CM_EXIT="$(output exit-code)" CM_SCORE="$(output score)" CM_GATE="$(output gate)" CM_GATE_PASSED="$(output gate-passed)" \
		CM_FLIP_RATE="$(output flip-rate)" CM_MAX_FLIP_RATE="$(output max-flip-rate)" bash "$root/scripts/gate.sh" >>"$log" 2>&1
}

# --- install ---
setup install
release
check "install from a build folder" install
check "version from the archive name" [ "$(output version)" = "0.1.0-SNAPSHOT-abc" ]
check "binary path" [ -x "$(output path)" ]
check "added to PATH" grep -q countermark-build "$GITHUB_PATH"
check "says what was checked" grep -q "sha256 checksum checked" "$log"

setup tampered
release
echo "extra" >>"$rel/countermark_0.1.0-SNAPSHOT-abc_linux_amd64.tar.gz"
check "a changed archive is refused" eval '! install'
check "the reason is given" grep -q "doesn't match checksums.txt" "$log"

setup unlisted
release
: >"$rel/checksums.txt"
check "an archive not in checksums.txt is refused" eval '! install'

setup unsigned
release
VERIFY=always
check "verify-signature always needs a signature" eval '! install'
check "the reason is given" grep -q "has no signature" "$log"
VERIFY=auto

setup badversion
# shellcheck disable=SC2016 # expanded later by eval
check "a bad version is refused" eval '! CM_VERSION="latest" CM_ARCHIVE_DIR="" CM_VERIFY=auto CM_RELEASE_URL=x bash "$root/scripts/fetch.sh" >>"$log" 2>&1'

# --- run ---
setup pass
release
install
GITHUB_EVENT_NAME=push BASE=20261210-090000.000 SUFFIX=-Linux runit
check "exit code" [ "$(output exit-code)" = 0 ]
check "score output" [ "$(output score)" = 80 ]
check "counts output" [ "$(output fail)" = 3 ]
# shellcheck disable=SC2016 # expanded later by eval
check "full run on push" eval '! grep -q -- "--sample" "$work/args"'
check "--yes and --json" grep -q -- "run --json --no-open --yes" "$work/args"
check "summary has the score" grep -q "## Countermark: 80" "$GITHUB_STEP_SUMMARY"
check "summary has the counts" grep -q "| 16 | 3 | 1 | 0 | 0 |" "$GITHUB_STEP_SUMMARY"
check "summary has the causes" grep -q "Wrong measure: Sales Amount used for revenue (2)" "$GITHUB_STEP_SUMMARY"
check "summary has the change" grep -q "+10 since the last run" "$GITHUB_STEP_SUMMARY"
check "summary names the artifact" grep -q "in the countermark-report-Linux artifact" "$GITHUB_STEP_SUMMARY"
check "report written" [ -f "$(output report)" ]
check "comment has the marker" grep -q "<!-- countermark -->" "$(output comment-file)"
check "run file for the baseline" [ -n "$(output run-file)" ]
check "gate passes" gate
check "comment has the credit link" grep -q "Tested with \[Countermark\](https://countermark.sh)" "$(output comment-file)"
# shellcheck disable=SC2016 # expanded later by eval
check "no consistency without --repeat" eval '! grep -q "Flip rate" "$(output comment-file)"'
check "no flip rate output without --repeat" [ -z "$(output flip-rate)" ]

setup sample
release
install
GITHUB_EVENT_NAME=pull_request UPLOAD=false runit
check "a sample on pull requests" grep -q -- "--sample 20" "$work/args"
# shellcheck disable=SC2016 # expanded later by eval
check "no artifact named when nothing is uploaded" eval '! grep -q "artifact" "$GITHUB_STEP_SUMMARY"'
check "the sample is said" grep -q "Asking a sample of up to 20 tests" "$log"

setup sample-off
release
install
GITHUB_EVENT_NAME=pull_request SAMPLE=0 GATE=60 ARGS="--concurrency 2" runit
# shellcheck disable=SC2016 # expanded later by eval
check "sample 0 asks everything" eval '! grep -q -- "--sample" "$work/args"'
check "gate and args passed" grep -q -- "--gate 60 --concurrency 2" "$work/args"

setup below
release
install
STUB_EXIT=1 STUB_SCORE=60 runit
check "below the gate is still reported" grep -q "below the gate of 75" "$GITHUB_STEP_SUMMARY"
check "gate fails the job" eval '! gate'
check "the reason is given" grep -q "Score 60 is below the gate of 75" "$log"

setup repeat
release
install
STUB_REPEAT=3 ARGS="--repeat 3" runit
check "--repeat passed" grep -q -- "--repeat 3" "$work/args"
check "comment has consistency" grep -q "Asked 3 times each. \*\*Right every time:\*\* 15 of 20. \*\*Flip rate:\*\* 10%." "$(output comment-file)"
# shellcheck disable=SC2016 # literal dollar signs
check "comment lists each run's answer" grep -qF '| Revenue for Bikes in 2025? | $4.2M, $3.9M, $4.2M |' "$(output comment-file)"
check "a | in a question is escaped" grep -qF '| Units of a\|b sold? | 12, 14, 12 |' "$(output comment-file)"
check "flip rate output" [ "$(output flip-rate)" = 10 ]
check "gate passes with flips and no limit" gate

setup flip-limit
release
install
STUB_EXIT=1 STUB_PASSED=true STUB_REPEAT=3 STUB_MAX=5 runit
check "the limit is in the comment" grep -q "Flip rate:\*\* 10% (allowed: 5%)." "$(output comment-file)"
check "flips over the limit fail the job" eval '! gate'
check "the reason is the flip rate" grep -q "Flip rate 10% is above the 5% allowed" "$log"
# shellcheck disable=SC2016 # expanded later by eval
check "not blamed on the score" eval '! grep -q "is below the gate" "$log"'

setup credit-off
release
install
STUB_CREDIT=false runit
# shellcheck disable=SC2016 # expanded later by eval
check "report.credit: false leaves the link out" eval '! grep -q "Tested with" "$(output comment-file)"'

setup credit-old
release
install
STUB_OLD=1 runit
check "an older countermark keeps the link" grep -q "Tested with" "$(output comment-file)"

setup missing-secret
release
install
STUB_EXIT=2 runit
check "the error is in the summary" grep -q "environment variable AGENT_TOKEN isn't set" "$GITHUB_STEP_SUMMARY"
check "gate fails with Countermark's exit code" eval '! gate'
check "exit code kept" [ "$(output exit-code)" = 2 ]

setup bad-sample
release
install
SAMPLE=lots runit
check "a bad sample is refused" grep -q 'sample is "lots"' "$log"

# --- secrets ---
# shellcheck disable=SC2016 # expanded later by eval
check "no output holds the secret" eval '! grep -rq -- "$CM_TEST_SECRET" "$base"'

if [ "$fails" -gt 0 ]; then
	echo "$fails failed"
	exit 1
fi
echo "all passed"
