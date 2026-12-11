# shellcheck shell=bash
# Shared helpers. Nothing here prints environment values: secrets reach
# Countermark through the environment and must never reach the log.

out() { printf '%s=%s\n' "$1" "$2" >> "$GITHUB_OUTPUT"; }

# fail prints an error annotation and stops the step.
fail() { printf '::error title=Countermark::%s\n' "$1"; exit 1; }

note() { printf '::notice title=Countermark::%s\n' "$1"; }
warn() { printf '::warning title=Countermark::%s\n' "$1"; }

# native turns a Git Bash path into a Windows one on Windows runners.
native() {
	if [ "${RUNNER_OS:-}" = "Windows" ] && command -v cygpath >/dev/null 2>&1; then
		cygpath -w "$1"
	else
		printf '%s\n' "$1"
	fi
}

# posix turns a Windows path into one bash can use.
posix() {
	if [ "${RUNNER_OS:-}" = "Windows" ] && command -v cygpath >/dev/null 2>&1; then
		cygpath -u "$1"
	else
		printf '%s\n' "$1"
	fi
}

sha256() {
	if command -v sha256sum >/dev/null 2>&1; then
		sha256sum "$1" | cut -d' ' -f1
	else
		shasum -a 256 "$1" | cut -d' ' -f1
	fi
}
