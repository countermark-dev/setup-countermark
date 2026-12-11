# shellcheck shell=bash
# Works out which release files this runner needs. Downloads nothing:
# the binary may already be in the cache.
set -euo pipefail
# shellcheck source=scripts/lib.sh
. "$GITHUB_ACTION_PATH/scripts/lib.sh"

case "${RUNNER_OS:-}" in
Linux) os=linux ext=tar.gz ;;
macOS) os=darwin ext=tar.gz ;;
Windows) os=windows ext=zip ;;
*) fail "Countermark has no build for runner OS ${RUNNER_OS:-unknown}." ;;
esac
case "${RUNNER_ARCH:-}" in
X64) arch=amd64 ;;
ARM64) arch=arm64 ;;
*) fail "Countermark has no build for runner architecture ${RUNNER_ARCH:-unknown}. Use an x64 or arm64 runner." ;;
esac
case "${CM_VERIFY:-auto}" in
auto | always | never) ;;
*) fail "verify-signature is \"${CM_VERIFY}\". Use auto, always or never." ;;
esac

version="${CM_VERSION#v}"
signature=false
if [ -n "${CM_ARCHIVE_DIR:-}" ]; then
	dir="$(posix "$CM_ARCHIVE_DIR")"
	[ -d "$dir" ] || fail "archive-dir $CM_ARCHIVE_DIR isn't a folder."
	archive=""
	if [ -n "$version" ] && [ -f "$dir/countermark_${version}_${os}_${arch}.${ext}" ]; then
		archive="countermark_${version}_${os}_${arch}.${ext}"
	else
		n=0
		for f in "$dir"/countermark_*_"${os}_${arch}.${ext}"; do
			[ -f "$f" ] || continue
			archive="$(basename "$f")"
			n=$((n + 1))
		done
		[ "$n" -eq 1 ] || fail "archive-dir has $n archives for ${os}_${arch}. Expected one."
		version="${archive#countermark_}"
		version="${version%_"${os}_${arch}.${ext}"}"
	fi
	[ -f "$dir/checksums.txt.sigstore.json" ] && signature=true
	files="$dir"
	install_dir="${RUNNER_TEMP}/countermark-build/${version}"
	out cacheable false
else
	printf '%s' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$' ||
		fail "version is \"${CM_VERSION}\". Use a release number such as 0.1.0."
	archive="countermark_${version}_${os}_${arch}.${ext}"
	files="${CM_RELEASE_URL%/}/v${version}"
	if curl -fsSIL --retry 3 -o /dev/null "$files/checksums.txt.sigstore.json"; then
		signature=true
	fi
	install_dir="$(posix "${RUNNER_TOOL_CACHE:-$RUNNER_TEMP}")/countermark/${version}/${arch}"
	out cacheable true
fi

need_cosign=false
if [ "$signature" = true ] && [ "${CM_VERIFY:-auto}" != never ] && ! command -v cosign >/dev/null 2>&1; then
	need_cosign=true
fi

out version "$version"
out archive "$archive"
out files "$files"
out install-dir "$(native "$install_dir")"
out need-cosign "$need_cosign"
