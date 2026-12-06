# Aus dem Healthy-Habits-Dienst (server/Dockerfile @ d3888a1, dort aus loose-ends @ 24a6da6) gekürzt: von den Contracts nur das Schema der Abschrift (D3, #283).
# Build-Kontext ist die Repo-Wurzel (docker build -f server/Dockerfile .); .dockerignore lässt nur package*.json, src, migrations und contracts/claude/schema zu.
# Kein PUBLIC_URL: die Adresse ist Pflicht und kommt beim Start, ohne sie endet der Dienst mit Exit 1. scripts/ und test/ fehlen im Image.
FROM node:26-slim
ENV NODE_ENV=production HOST=0.0.0.0 PORT=8080
WORKDIR /app/server
COPY --chown=node:node server/package.json server/package-lock.json ./
RUN npm ci --omit=dev
COPY --chown=node:node server/src ./src
COPY --chown=node:node server/migrations ./migrations
# D3 (#283): die Schema-Datei der Abschrift, gleicher relativer Pfad wie im Repo (src/transcripts.ts lädt sie beim Start).
COPY --chown=node:node contracts/claude/schema /app/contracts/claude/schema
USER node
EXPOSE 8080
CMD ["node", "src/main.ts"]
