# olly — Ollama + coding-harness sandbox

One command to run a local Ollama server with a coding harness on top, inside a
hardened, resource-limited Docker sandbox. Pi is the default harness; one image
is built per harness.

## Quick start

```bash
cd image && ./build.sh              # builds ollama-docker:pi
docker run --rm -v ollama:/home/olly/.ollama --entrypoint ollama ollama-docker:pi pull llama3.1:8b
./olly                              # launch (pi)
```

## Harnesses

One image per harness — `HARNESS` is chosen at build time:

```bash
HARNESS=claude ./build.sh           # → ollama-docker:claude
```

Run whichever with the launcher subcommand:

```bash
./olly                        # pi (default)
./olly claude                 # Claude Code
./olly claude --network none  # claude, air-gapped
```

Each harness gets its own config volume and never sees the others'; models stay
on a single shared `ollama` volume.

## Docs

- [`image/README.md`](image/README.md) — full configuration, security model, harnesses, model management.
- [`probe/README.md`](probe/README.md) — opt-in egress probe for evidence gathering.

## Security

Non-root (user `olly`, uid 1000), `--cap-drop=ALL`, memory/CPU/pid limits, workspace
isolation, optional air-gap (`NETWORK=none`). See [`image/README.md`](image/README.md)
for the full model.
