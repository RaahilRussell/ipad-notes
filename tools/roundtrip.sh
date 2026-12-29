#!/bin/bash
# Round trips on the app's real core, on Linux or a Mac. See tools/roundtrip/README.md.
# Without Swift on the machine, it uses Docker's official Swift image.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
export SCRATCH="${SCRATCH:-$here/tools/roundtrip/.build}"
mkdir -p "$SCRATCH"
if command -v swift >/dev/null; then
  swift build --package-path "$here/tools/roundtrip" --scratch-path "$SCRATCH" -c release 1>&2
  exec "$SCRATCH/release/RoundTrip" "$@"
fi
run() { docker run --rm -v "$here:$here" -v "$SCRATCH:$SCRATCH" -w "$here" swift:6.2-noble "$@"; }
run swift build --package-path "$here/tools/roundtrip" --scratch-path "$SCRATCH" -c release 1>&2
run "$SCRATCH/release/RoundTrip" "$@"
