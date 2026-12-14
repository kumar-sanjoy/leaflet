#!/usr/bin/env bash
# Copies the exported LeafNet artifacts into this app's asset bundle.
#
# The LeafNet training repository lives outside this project. Pass its
# artifacts directory when the model or labels are re-exported:
#
#   tool/sync_artifacts.sh /path/to/LeafNet/LeafNet_artifacts
#
# Without an argument the script uses $LEAFNET_ARTIFACTS, then falls back to a
# sibling checkout at ../LeafNet/LeafNet_artifacts.
set -euo pipefail

cd "$(dirname "$0")/.."

find_artifacts() {
  if [[ -n "${1:-}" ]]; then
    echo "$1"
    return 0
  fi
  if [[ -n "${LEAFNET_ARTIFACTS:-}" ]]; then
    echo "$LEAFNET_ARTIFACTS"
    return 0
  fi
  local candidate
  for candidate in ../LeafNet/LeafNet_artifacts ../leafnet/LeafNet_artifacts; do
    if [[ -d "$candidate" ]]; then
      echo "$candidate"
      return 0
    fi
  done
  return 0
}

SRC="$(find_artifacts "${1:-}")"
if [[ -z "$SRC" || ! -d "$SRC" ]]; then
  echo "Could not find the LeafNet artifacts directory." >&2
  echo "Usage: tool/sync_artifacts.sh /path/to/LeafNet_artifacts" >&2
  echo "       LEAFNET_ARTIFACTS=/path/to/LeafNet_artifacts tool/sync_artifacts.sh" >&2
  exit 1
fi

cp "$SRC/LeafNet_fp32.onnx" assets/models/LeafNet.onnx
cp "$SRC/LeafNet_labels.json" assets/data/labels.json

echo "Synced from $SRC:"
ls -lh assets/models/LeafNet.onnx assets/data/labels.json
