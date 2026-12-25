FROM node:22-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates git && rm -rf /var/lib/apt/lists/* \
  && npm install -g @anthropic-ai/claude-code && claude --version && mkdir /dati && chown node:node /dati
COPY coach.mjs letture.mjs /app/
USER node
ENV HOME=/dati CARTELLA=/dati DISABLE_AUTOUPDATER=1
CMD ["node", "/app/coach.mjs"]
