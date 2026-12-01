FROM ollama/ollama:latest

ARG HARNESS=pi
ENV HARNESS=$HARNESS

# Some networks block plain-HTTP (port 80) apt mirrors; prefer HTTPS.
RUN sed -i -e 's|http://archive.ubuntu.com|https://archive.ubuntu.com|g' \
           -e 's|http://security.ubuntu.com|https://security.ubuntu.com|g' \
           -e 's|http://ports.ubuntu.com|https://ports.ubuntu.com|g' \
           /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources 2>/dev/null || true

RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates gnupg git ripgrep fd-find jq \
    && mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg \
    && echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_26.x nodistro main" | tee /etc/apt/sources.list.d/nodesource.list

RUN apt-get update && apt-get install -y --no-install-recommends nodejs \
    && apt-get purge -y gnupg \
    && apt-get autoremove -y \
    && rm -rf /var/lib/apt/lists/*

# Install only the selected harness CLI (one lean image per harness).
RUN case "$HARNESS" in \
      pi) npm install -g --ignore-scripts @earendil-works/pi-coding-agent ;; \
      claude) npm install -g @anthropic-ai/claude-code ;; \
      *) echo "unsupported harness: $HARNESS" >&2; exit 1 ;; \
    esac

# Ubuntu 24.04 ships a uid-1000 "ubuntu" user; rename it to "olly" so the
# image has a single consistent non-root identity (uid/gid 1000, home
# /home/olly). Renaming (vs useradd) preserves uid 1000 for bind mounts.
RUN groupmod -n olly ubuntu \
 && usermod -l olly -d /home/olly ubuntu

# Shared ollama dir, owned by olly — a named volume mounted here is seeded
# from this dir on first use (ownership included), so it must exist and be
# owned by the non-root user before USER below.
RUN mkdir -p /home/olly/.ollama && chown -R olly:olly /home/olly

RUN mkdir -p /workspace && chown -R olly:olly /workspace

WORKDIR /workspace

ENV HOME=/home/olly

COPY --chown=olly:olly entrypoint.sh /home/olly/entrypoint.sh
COPY --chown=olly:olly ollama-env.sh /home/olly/ollama-env.sh

# pi-only extension: stage it, then install only when building the pi harness.
COPY --chown=olly:olly model-manager.ts /home/olly/model-manager.ts
# Each harness pre-creates its own config dir (owned by olly) so its
# named volume seeds with the right owner and never comes up root-owned.
# Every harness gets its own branch; an unknown harness is a hard error.
RUN case "$HARNESS" in \
      pi) \
        mkdir -p /home/olly/.pi/agent/extensions && \
        mv /home/olly/model-manager.ts /home/olly/.pi/agent/extensions/ && \
        chown -R olly:olly /home/olly/.pi ;; \
      claude) \
        rm -f /home/olly/model-manager.ts && \
        mkdir -p /home/olly/.claude && \
        chown -R olly:olly /home/olly/.claude ;; \
      *) echo "unsupported harness: $HARNESS" >&2; exit 1 ;; \
    esac

RUN chmod +x /home/olly/entrypoint.sh

USER olly

HEALTHCHECK --interval=30s --timeout=5s --retries=3 --start-period=15s \
    CMD . /home/olly/ollama-env.sh && curl -sf "$OLLAMA_URL/api/tags" || exit 1

ENTRYPOINT ["/home/olly/entrypoint.sh"]

