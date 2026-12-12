# shellcheck shell=bash
# Downloads Countermark, checks the signature and the sha256 checksum, and
# adds it to PATH. A cached binary was checked when it was saved.
set -euo pipefail
# shellcheck source=scripts/lib.sh
. "$GITHUB_ACTION_PATH/scripts/lib.sh"

# Dots as [.], not backslash-dot: on Windows, Git Bash turns a backslash in
# an argument into a slash before cosign.exe sees it.
SIGNER='^https://github[.]com/countermark-dev/countermark/[.]github/workflows/release[.]yml@refs/tags/v'
ISSUER='https://token.actions.githubusercontent.com'

dir="$(posix "$CM_INSTALL_DIR")"
exe=countermark
[ "${RUNNER_OS:-}" = "Windows" ] && exe=countermark.exe

if [ "${CM_CACHED:-}" = "true" ] && [ -x "$dir/$exe" ]; then
	echo "Using Countermark $CM_VERSION from the cache."
else
	tmp="$(mktemp -d)"
	get() {
		case "$CM_FILES" in
		http://* | https://*)
			curl -fsSL --retry 3 -o "$tmp/$1" "$CM_FILES/$1" 2>/dev/null
			;;
		*)
			[ -f "$(posix "$CM_FILES")/$1" ] && cp "$(posix "$CM_FILES")/$1" "$tmp/$1"
			;;
		esac
	}
	get "$CM_ARCHIVE" || fail "Couldn't download $CM_ARCHIVE for Countermark $CM_VERSION. Check that the version exists: https://github.com/countermark-dev/countermark/releases"
	get checksums.txt || fail "Couldn't download checksums.txt for Countermark $CM_VERSION."

	checked="sha256 checksum"
	if [ "${CM_VERIFY:-auto}" != never ] && get checksums.txt.sigstore.json; then
		command -v cosign >/dev/null 2>&1 || fail "cosign isn't installed, so the signature can't be checked."
		if ! why="$(cosign verify-blob --bundle "$tmp/checksums.txt.sigstore.json" \
			--certificate-identity-regexp "$SIGNER" --certificate-oidc-issuer "$ISSUER" \
			"$tmp/checksums.txt" 2>&1)"; then
			printf '%s\n' "$why" >&2
			fail "The signature on checksums.txt doesn't match a Countermark release. Nothing was installed."
		fi
		checked="signature and sha256 checksum"
	elif [ "${CM_VERIFY:-auto}" = always ]; then
		fail "Countermark $CM_VERSION has no signature, and verify-signature is always. Nothing was installed."
	fi

	want="$(awk -v f="$CM_ARCHIVE" '{ n = $2; sub(/^\*/, "", n) } n == f { print $1 }' "$tmp/checksums.txt")"
	[ -n "$want" ] || fail "$CM_ARCHIVE isn't listed in checksums.txt. Nothing was installed."
	got="$(sha256 "$tmp/$CM_ARCHIVE")"
	[ "$want" = "$got" ] || fail "The sha256 of $CM_ARCHIVE doesn't match checksums.txt. Nothing was installed."

	rm -rf "$dir"
	mkdir -p "$dir"
	case "$CM_ARCHIVE" in
	*.zip)
		if command -v unzip >/dev/null 2>&1; then
			unzip -q -o "$tmp/$CM_ARCHIVE" -d "$dir"
		else
			pwsh -NoProfile -Command "Expand-Archive -Force -LiteralPath '$(native "$tmp/$CM_ARCHIVE")' -DestinationPath '$(native "$dir")'"
		fi
		;;
	*) tar -xzf "$tmp/$CM_ARCHIVE" -C "$dir" ;;
	esac
	rm -rf "$tmp"
	[ -f "$dir/$exe" ] || fail "$CM_ARCHIVE has no $exe in it."
	chmod +x "$dir/$exe"
	echo "Installed Countermark $CM_VERSION ($checked checked)."
fi

native "$dir" >> "$GITHUB_PATH"
out path "$(native "$dir/$exe")"
out version "$CM_VERSION"
