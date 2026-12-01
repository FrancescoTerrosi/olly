# Ollama + Coding Harness — Docker Setup

One container, one command — Ollama serving local models with a coding harness on top (Pi by default; one image per harness).

## Quick Start

```bash
# 1. Build the image (defaults to the Pi harness)
cd image && ./build.sh

# 2. Pull at least one model into the 'ollama' volume, e.g.:
docker run --rm -v ollama:/root/.ollama ollama/ollama:latest pull llama3.1:8b

# 3. Launch (from the repo root)
./olly
```

For the Pi harness, the entrypoint auto-discovers every model in the volume at startup and registers it in Pi's `models.json`.

## Harnesses

The image is built for **one harness at a time** to keep it lean. The harness is chosen at build time via `HARNESS` (default `pi`) and the image is tagged `ollama-docker:<harness>`:

```bash
cd image && ./build.sh            # → ollama-docker:pi
HARNESS=claude ./build.sh         # → ollama-docker:claude
```

Run a harness with `./olly <harness>` (e.g. `./olly claude`); the harness arg just selects the `ollama-docker:<harness>` image and its config volume. `pi` and `claude` are wired in — the Dockerfile's `HARNESS` case is extended one harness at a time as each CLI's install step is verified. `claude` (Claude Code) is installed but not yet runtime-verified against `ollama launch claude`. Non-pi harnesses use Ollama's model selection directly (no `models.json` bootstrap). The `claude` image disables Claude Code telemetry, error reporting, surveys/auto-updates, and the plugin marketplace by default; for a hard guarantee run it air-gapped (`NETWORK=none`) — the WebFetch domain-preflight check is the one thing env vars don't cover (`skipWebFetchPreflight` in `~/.claude/settings.json`).

## Configuration

All launcher settings are controlled via environment variables:

| Variable | Default | Purpose |
|----------|---------|---------|
| `IMAGE` | `ollama-docker:pi` | Docker image to run (selects the harness image) |
| `WORKSPACE` | `$(pwd)/workspace` | Host directory mounted at `/workspace` |
| `MEMORY` | `8g` | Container memory limit |
| `CPUS` | `4` | Container CPU limit |
| `PIDS_LIMIT` | `256` | Max processes inside container |
| `NETWORK` | *(default bridge)* | Set to `none` for air-gapped mode |
| `HARNESS` | `pi` | Harness to run (same as `./olly <harness>`) |
| `PROFILE` | `<harness>` | Named volume for config/session state (default = harness name; models stay shared) |

```bash
# Tight security + air-gapped + 16 GB
WORKSPACE=./safe-dir NETWORK=none MEMORY=16g CPUS=8 ./olly
```

Extra flags given on the command line are passed straight to `docker run`:

```bash
./olly --network none
```

### Inside the container (entrypoint env vars)

| Variable | Default | Purpose |
|----------|---------|---------|
| `OLLAMA_HOST` | `127.0.0.1` | Ollama listen address (may include `:port`) |
| `OLLAMA_PORT` | `11434` | Ollama listen port (used only if `OLLAMA_HOST` has no port) |
| `PI_AGENT_DIR` | `/home/olly/.pi/agent` | Pi config directory |
| `HARNESS` | `pi` | Harness to launch (baked in at build time) |

## Security

This image applies several hardening measures:

- **Non-root user** — everything runs as uid 1000 (`HOME=/home/olly`)
- **Capability drop** — `--cap-drop=ALL` with only `NET_RAW` added back
- **Resource limits** — Memory, CPU, and pid limits applied by default
- **Workspace isolation** — Mounts a dedicated `workspace/` subdirectory, not `$(pwd)` directly
- **Optional air-gap** — Set `NETWORK=none` to disable networking entirely

State lives in two named volumes: `ollama` (models, always shared across harnesses) and a per-harness config/session volume named by `PROFILE` (defaults to the harness name, e.g. `pi` or `claude`), mounted at each harness's own config directory. Harnesses never see each other's config. Set `PROFILE` to a different name for an isolated, throwaway session.

> **Warning:** Even with these measures, the agent can read/write files in the mounted workspace and (unless air-gapped) make network requests. Treat the workspace accordingly.

## Model Management

The Pi agent ships with `add_model`, `remove_model`, and `list_models` tools. Models are auto-discovered and merged into `models.json` at startup — existing entries (including models added at runtime) are never clobbered. The extension resolves the config path the same way pi itself does (`MODELS_PATH` override, then the agent dir), so it works for any user the agent runs as.

## Files

| File | Purpose |
|------|---------|
| `image/Dockerfile` | Builds the container image |
| `image/entrypoint.sh` | Startup script: boot Ollama, discover models (pi), launch harness |
| `image/model-manager.ts` | Pi extension for model management tools |
| `image/build.sh` | One-command image builder (tags by `HARNESS`) |
| `olly` | Convenience launcher script (repo root) |