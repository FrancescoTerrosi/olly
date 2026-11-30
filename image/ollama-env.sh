#!/bin/sh
# Resolve Ollama's listen address into OLLAMA_URL and export OLLAMA_HOST
# for `ollama serve`. Shared by the entrypoint and the image HEALTHCHECK
# so both always agree on the URL.
#
# OLLAMA_HOST follows Ollama's convention and may embed a port
# (e.g. "0.0.0.0:11434"); OLLAMA_PORT is honored only when OLLAMA_HOST
# has no embedded port.

RAW_HOST="${OLLAMA_HOST:-127.0.0.1}"
RAW_HOST="${RAW_HOST#*://}"          # strip scheme if present
OLLAMA_BASE="${RAW_HOST%%/*}"        # strip any path

OLLAMA_HOSTNAME="$OLLAMA_BASE"
OLLAMA_PORT="${OLLAMA_PORT:-11434}"

case "$OLLAMA_BASE" in
  *:*)
    maybe_port="${OLLAMA_BASE##*:}"
    case "$maybe_port" in
      ''|*[!0-9]*) ;;                 # empty or non-numeric: not a port
      *)
        OLLAMA_HOSTNAME="${OLLAMA_BASE%:*}"
        OLLAMA_PORT="$maybe_port"
        ;;
    esac
    ;;
esac

OLLAMA_URL="http://${OLLAMA_HOSTNAME}:${OLLAMA_PORT}"
export OLLAMA_HOST="${OLLAMA_HOSTNAME}:${OLLAMA_PORT}"
export OLLAMA_URL
