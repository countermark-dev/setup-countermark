# shellcheck shell=bash
# Posts the result on the pull request, or updates the comment posted by
# an earlier run.
set -uo pipefail
# shellcheck source=scripts/lib.sh
. "$GITHUB_ACTION_PATH/scripts/lib.sh"

repo="$GITHUB_REPOSITORY"
body="$(jq -Rs '{body: .}' "$(posix "$CM_COMMENT_FILE")")"
id="$(gh api "repos/$repo/issues/$CM_PR/comments" --paginate \
	--jq '.[] | select(.body | startswith("<!-- countermark -->")) | .id' 2>/dev/null | head -n 1)"
if [ -n "$id" ]; then
	printf '%s' "$body" | gh api -X PATCH "repos/$repo/issues/comments/$id" --input - >/dev/null 2>&1 &&
		echo "Updated the Countermark comment on pull request #$CM_PR." && exit 0
else
	printf '%s' "$body" | gh api -X POST "repos/$repo/issues/$CM_PR/comments" --input - >/dev/null 2>&1 &&
		echo "Commented on pull request #$CM_PR." && exit 0
fi
warn "Couldn't comment on pull request #$CM_PR. The token needs pull-requests: write. Pull requests from forks get a read-only token."
