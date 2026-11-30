FROM ollama/ollama:latest

ARG HARNESS=pi
ENV HARNESS=$HARNESS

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
      *) echo "unsupported harness: $HARNESS" >&2; exit 1 ;; \
    esac

RUN mkdir -p /home/olly/.ollama && chown -R 1000:1000 /home/olly

RUN mkdir -p /workspace && chown -R 1000:1000 /workspace

WORKDIR /workspace

ENV HOME=/home/olly

COPY --chown=1000:1000 entrypoint.sh /home/olly/entrypoint.sh

# pi-only extension: stage it, then install only when building the pi harness.
COPY --chown=1000:1000 model-manager.ts /home/olly/model-manager.ts
RUN if [ "$HARNESS" = "pi" ]; then \
      mkdir -p /home/olly/.pi/agent/extensions && \
      mv /home/olly/model-manager.ts /home/olly/.pi/agent/extensions/ && \
      chown -R 1000:1000 /home/olly/.pi; \
    else \
      rm -f /home/olly/model-manager.ts; \
    fi

RUN chmod +x /home/olly/entrypoint.sh

USER 1000:1000

HEALTHCHECK --interval=30s --timeout=5s --retries=3 --start-period=15s \
    CMD curl -sf http://127.0.0.1:11434/api/tags || exit 1

ENTRYPOINT ["/home/olly/entrypoint.sh"]

