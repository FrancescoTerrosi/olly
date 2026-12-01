#!/bin/bash
set -euo pipefail

# ── Configurable paths ─────────────────────────────────────────────
# OLLAMA_HOST/OLLAMA_PORT parsing is shared with the image HEALTHCHECK
# via ollama-env.sh, so the entrypoint and health probe always agree on
# the URL. It exports OLLAMA_HOST (for `ollama serve`) and OLLAMA_URL.
. /home/olly/ollama-env.sh

PI_AGENT_DIR="${PI_AGENT_DIR:-/home/olly/.pi/agent}"
MODELS_FILE="${PI_AGENT_DIR}/models.json"
HARNESS="${HARNESS:-pi}"

echo 'Starting Ollama server...'

OLLAMA_LOG="${OLLAMA_LOG:-/tmp/ollama-serve.log}"
ollama serve > "$OLLAMA_LOG" 2>&1 &
OLLAMA_PID=$!

# ── Wait for Ollama to be ready (bounded) ─────────────────────
READY=false
OLLAMA_START_TIMEOUT="${OLLAMA_START_TIMEOUT:-60}"
attempt=1
while [ "$attempt" -le "$OLLAMA_START_TIMEOUT" ]; do
  if curl -s --max-time 2 "${OLLAMA_URL}/api/tags" | grep -q "models"; then
    READY=true
    break
  fi
  if ! kill -0 "$OLLAMA_PID" 2>/dev/null; then
    break   # serve process died
  fi
  echo "Ollama is booting up..."
  sleep 1
  attempt=$((attempt + 1))
done

if [ "$READY" != true ]; then
  echo "✗ Ollama failed to start within ${OLLAMA_START_TIMEOUT}s" >&2
  echo "── Last 20 lines of ${OLLAMA_LOG} ──" >&2
  tail -n 20 "$OLLAMA_LOG" >&2 || true
  exit 1
fi

if [ "$HARNESS" = "pi" ]; then

echo "Ollama is ready. Discovering models..."

# ── Fetch model list ───────────────────────────────────────────
MODEL_NAMES=$(curl -s "${OLLAMA_URL}/api/tags" | jq -r '.models[].name // empty')

mkdir -p "$PI_AGENT_DIR"

# ── Handle zero models ─────────────────────────────────────────
if [ -z "$MODEL_NAMES" ]; then
  echo ""
  echo "╔══════════════════════════════════════════════════════════════╗"
  echo "║  ⚠  No Ollama models found!                                 ║"
  echo "║                                                            ║"
  echo "║  Pull at least one model before launching. Examples:       ║"
  echo "║    ollama pull llama3.1:8b                                  ║"
  echo "║    ollama pull qwen2.5:7b                                   ║"
  echo "║                                                            ║"
  echo "║  Then restart this container.                              ║"
  echo "╚══════════════════════════════════════════════════════════════╝"
  echo ""

  # Write a minimal models.json only if none exists (or it's invalid),
  # so Pi doesn't crash on a missing file — never clobber an existing
  # config that may hold models added at runtime or by other instances.
  if ! jq -e . "$MODELS_FILE" >/dev/null 2>&1; then
    cat > "$MODELS_FILE" <<EOF
{
  "providers": {
    "ollama": {
      "api": "openai-completions",
      "apiKey": "ollama",
      "baseUrl": "${OLLAMA_URL}/v1",
      "models": []
    }
  }
}
EOF
  fi

  echo "No models available — Pi will launch with an empty model list."
fi

# ── Build discovered model entries ─────────────────────────────
# models.json may already contain models added at runtime (via the
# add_model tool) or written by other instances sharing this volume.
# Merge instead of clobbering: existing entries are kept as-is, and
# only models not already present are appended.
echo "Merging discovered models into $MODELS_FILE..."

TMP_DISCOVERED=$(mktemp)
echo "[" > "$TMP_DISCOVERED"

FIRST=true
while IFS= read -r MODEL; do
  # Fetch per-model metadata
  MODEL_INFO=$(curl -s "${OLLAMA_URL}/api/show" \
    -H "Content-Type: application/json" \
    -d "{\"name\": \"$MODEL\"}")

  # Extract context length: find namespace-prefixed key (e.g. deepseek4.context_length)
  CTX=$(echo "$MODEL_INFO" | jq -r '[((.model_info // {}) | to_entries[]) | select(.key | endswith(".context_length")) | .value] | max // 128000' 2>/dev/null) || CTX=128000

  # Detect capabilities
  HAS_VISION=$(echo "$MODEL_INFO" | jq -r '(.capabilities | index("vision")) != null' 2>/dev/null) || HAS_VISION=false
  HAS_REASONING=$(echo "$MODEL_INFO" | jq -r '(.capabilities | index("thinking")) != null' 2>/dev/null) || HAS_REASONING=false

  if [ "$HAS_VISION" = "true" ]; then
    INPUT='["text","image"]'
  else
    INPUT='["text"]'
  fi

  # Build the entry with jq so ids are JSON-escaped safely
  ENTRY=$(jq -n \
    --arg id "$MODEL" \
    --argjson ctx "$CTX" \
    --argjson input "$INPUT" \
    --argjson reasoning "$HAS_REASONING" \
    '{_launch: true, contextWindow: $ctx, id: $id, input: $input, reasoning: $reasoning}') || {
      echo "  ⚠ $MODEL: could not parse metadata, skipping"
      continue
    }

  # Add comma separator between entries
  if [ "$FIRST" = true ]; then
    FIRST=false
  else
    echo "," >> "$TMP_DISCOVERED"
  fi
  printf '%s' "$ENTRY" >> "$TMP_DISCOVERED"

  echo "  ✓ $MODEL (ctx=$CTX, vision=$HAS_VISION, reasoning=$HAS_REASONING)"
done <<< "$MODEL_NAMES"
echo "]" >> "$TMP_DISCOVERED"

# ── Merge discovered entries into models.json ──────────────────
if jq -e . "$MODELS_FILE" >/dev/null 2>&1; then
  # Existing valid config: preserve manually added models, other
  # providers, and any custom api/apiKey/baseUrl; append only new ids.
  cp "$MODELS_FILE" "${MODELS_FILE}.bak"
  if jq --slurpfile discovered "$TMP_DISCOVERED" \
        --arg baseUrl "${OLLAMA_URL}/v1" \
        --arg api "openai-completions" --arg apiKey "ollama" '
      (.providers.ollama // {}) as $ep |
      ($ep.models // []) as $em |
      .providers.ollama = ($ep + {
        api: ($ep.api // $api),
        apiKey: ($ep.apiKey // $apiKey),
        baseUrl: ($ep.baseUrl // $baseUrl),
        models: (reduce ($em + ($discovered[0] | map(select(.id as $id | ($em | any(.id == $id)) | not))))[] as $m ([]; if any(.[]; .id == $m.id) then . else . + [$m] end))
      })
    ' "$MODELS_FILE" > "${MODELS_FILE}.new" 2>/dev/null; then
    mv "${MODELS_FILE}.new" "$MODELS_FILE"
  else
    echo "⚠ Merge failed — keeping existing models.json" >&2
  fi
  rm -f "${MODELS_FILE}.new" "${MODELS_FILE}.bak"
else
  # No valid existing config — generate a fresh one.
  jq -n --slurpfile discovered "$TMP_DISCOVERED" \
     --arg baseUrl "${OLLAMA_URL}/v1" \
     '{providers: {ollama: {api: "openai-completions", apiKey: "ollama", baseUrl: $baseUrl, models: $discovered[0]}}}' \
     > "$MODELS_FILE"
fi
rm -f "$TMP_DISCOVERED"

echo ""
echo "Discovered $(echo "$MODEL_NAMES" | wc -l) model(s)."

fi

# ── Harness-specific environment ─────────────────────────────────
case "$HARNESS" in
  claude)
    # Keep Claude Code from phoning home: disable telemetry, error
    # reporting, surveys/auto-updates, and the plugin marketplace.
    # (WebFetch's domain preflight is a settings.json key, not env.)
    export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
    export DISABLE_TELEMETRY=1
    export DISABLE_ERROR_REPORTING=1
    export CLAUDE_CODE_DISABLE_OFFICIAL_MARKETPLACE_AUTOINSTALL=1
    ;;
esac

echo "Launching harness: $HARNESS"
exec ollama launch "$HARNESS"