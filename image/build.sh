#!/bin/bash
# Build the ollama-docker image (one image per harness)
set -euo pipefail

HARNESS="${HARNESS:-pi}"
IMAGE="${IMAGE:-ollama-docker:$HARNESS}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "Building image: $IMAGE"
echo "Harness:        $HARNESS"
echo "Context:        $SCRIPT_DIR"
echo ""

docker build --no-cache --build-arg HARNESS="$HARNESS" -t "$IMAGE" "$SCRIPT_DIR"

echo ""
echo "✓ Build complete: $IMAGE"
echo ""
echo "Next steps:"
echo "  1. Pull at least one model (into the 'ollama' volume)"
echo "  2. Launch with:  IMAGE=$IMAGE ./olly   (from the repo root)"
