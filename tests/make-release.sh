#!/usr/bin/env bash
# Builds a fake Linux x64 release in the folder given: an archive holding
# the stub countermark, and checksums.txt.
set -euo pipefail
rel="$1"
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$rel/pkg"
cp "$root/tests/stub-countermark.sh" "$rel/pkg/countermark"
chmod +x "$rel/pkg/countermark"
tar -czf "$rel/countermark_0.1.0-SNAPSHOT-abc_linux_amd64.tar.gz" -C "$rel/pkg" countermark
rm -rf "$rel/pkg"
cd "$rel"
{ sha256sum countermark_*.tar.gz 2>/dev/null || shasum -a 256 countermark_*.tar.gz; } >checksums.txt
