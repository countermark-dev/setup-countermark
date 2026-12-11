# shellcheck shell=bash
# Finds the last run on the baseline branch and puts its results where
# `countermark diff` can read them. A missing baseline is not an error.
set -uo pipefail
# shellcheck source=scripts/lib.sh
. "$GITHUB_ACTION_PATH/scripts/lib.sh"

branch="${CM_BASELINE_BRANCH:-main}"
is_baseline=false
case "${GITHUB_EVENT_NAME:-}" in
push | schedule | workflow_dispatch)
	[ "${GITHUB_REF:-}" = "refs/heads/$branch" ] && is_baseline=true
	;;
esac
out is-baseline "$is_baseline"

# The workflow file, from owner/repo/.github/workflows/file.yml@ref.
wf="${GITHUB_WORKFLOW_REF:-}"
wf="${wf#"${GITHUB_REPOSITORY:-}/"}"
wf="${wf%%@*}"
if [ -z "$wf" ] || ! command -v gh >/dev/null 2>&1; then
	echo "No baseline: can't tell which workflow this is."
	exit 0
fi

ids="$(gh run list -R "$GITHUB_REPOSITORY" --workflow "$(basename "$wf")" --branch "$branch" --limit 20 \
	--json databaseId,status --jq '.[] | select(.status == "completed") | .databaseId' 2>/dev/null)" || {
	warn "Couldn't list earlier runs on $branch, so there's no comparison. The token needs actions: read."
	exit 0
}

dest="${RUNNER_TEMP}/countermark-baseline"
for id in $ids; do
	[ "$id" = "${GITHUB_RUN_ID:-}" ] && continue
	rm -rf "$dest"
	if gh run download "$id" -R "$GITHUB_REPOSITORY" -n "countermark-baseline${CM_SUFFIX:-}" -D "$dest" >/dev/null 2>&1; then
		f=""
		for g in "$dest"/*.json; do
			[ -f "$g" ] && { f="$g"; break; }
		done
		[ -n "$f" ] || continue
		mkdir -p .countermark/runs
		cp "$f" .countermark/runs/
		run_id="$(basename "$f" .json)"
		out run-id "$run_id"
		echo "Comparing with run $run_id from $branch (workflow run $id)."
		exit 0
	fi
done
echo "No baseline yet: no earlier run on $branch saved one. It will be saved by the next run there."
