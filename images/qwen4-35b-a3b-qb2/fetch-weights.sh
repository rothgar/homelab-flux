#!/usr/bin/env bash
# Downloads the weights the bundle's run.sh expects (its pinned TT_QWEN_WEIGHTS_REPO at
# TT_MODEL_WEIGHTS_REVISION, ~43 GB) into the Hugging Face hub layout run.sh searches:
# $HF_HUB_CACHE, else $HF_HOME/hub. Runs as the Deployment's initContainer and as a one-off Job
# to pre-pull on qb2's model disk. Resumable: a file is moved into place only after its sha256
# matches the one Hugging Face lists for it, so a finished file is never fetched twice and an
# interrupted one continues from its .part.
set -euo pipefail

BUNDLE="${BUNDLE:-/opt/bundle}"
# run.sh's dry-run prints "TT_QWEN_WEIGHTS_REPO=<repo> TT_MODEL_WEIGHTS_REVISION=<rev>" first.
read -r repo_kv rev_kv < <(TT_MODEL_PRINT=1 bash "$BUNDLE/run.sh" | head -n 1)
REPO="${repo_kv#TT_QWEN_WEIGHTS_REPO=}"
REV="${rev_kv#TT_MODEL_WEIGHTS_REVISION=}"
HUB="${HF_HUB_CACHE:-${HF_HOME:?set HF_HOME or HF_HUB_CACHE}/hub}"
ROOT="$HUB/models--${REPO//\//--}"
SNAP="$ROOT/snapshots/$REV"
BASE="https://huggingface.co/$REPO/resolve/$REV"

# The files run.sh's own download fallback fetches.
FILES=(config.json generation_config.json preprocessor_config.json tokenizer_config.json tokenizer.json
       dflash2_config.json dflash2-bfp8.ttq vision-bfp8.ttq ple-table-bfp8.bin model-bfp4e-bfp8d-mtp.ttq)

mkdir -p "$SNAP" "$ROOT/refs"
echo "fetch-weights: $REPO@$REV -> $SNAP" >&2
df -h "$HUB" >&2

for f in "${FILES[@]}"; do
  if [[ -f "$SNAP/$f" ]]; then
    echo "fetch-weights: $f present" >&2
    continue
  fi
  # LFS files carry their sha256 in x-linked-etag; small git files have none and are not checked.
  sha="$(curl -fsSI "$BASE/$f" | tr -d '\r' | sed -n 's/^x-linked-etag: *"\{0,1\}\([0-9a-f]\{64\}\)"\{0,1\}$/\1/Ip' | head -n 1)"
  echo "fetch-weights: fetching $f ${sha:+(sha256 $sha)}" >&2
  curl -fL --retry 10 --retry-all-errors --continue-at - -o "$SNAP/$f.part" "$BASE/$f"
  if [[ -n "$sha" ]]; then
    echo "$sha  $SNAP/$f.part" | sha256sum -c - >&2 || { rm -f "$SNAP/$f.part"; exit 1; }
  fi
  mv "$SNAP/$f.part" "$SNAP/$f"
done

printf '%s\n' "$REV" > "$ROOT/refs/main"
echo "fetch-weights: done ($(du -sh "$SNAP" | cut -f1))" >&2
