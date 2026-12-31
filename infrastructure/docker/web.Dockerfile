# AI Vision Assistant — web image (Next.js).
# Build from the repository root:
#   docker build -f infrastructure/docker/web.Dockerfile --build-arg AVA_API_URL=http://api:8000 -t ava-web .
# AVA_API_URL is baked into the /api/v1 rewrite at build time (Next.js routes manifest).
FROM node:22-slim AS build
ENV NEXT_TELEMETRY_DISABLED=1
WORKDIR /web
COPY apps/web/package.json apps/web/pnpm-lock.yaml ./
# Optional build secret `ca` for TLS-intercepting proxies (see DEPLOYMENT_GUIDE.md §5).
RUN --mount=type=secret,id=ca,required=false \
    if [ -f /run/secrets/ca ]; then export NODE_EXTRA_CA_CERTS=/run/secrets/ca; fi \
 && corepack enable && pnpm install --frozen-lockfile
COPY apps/web/ ./
ARG AVA_API_URL=http://api:8000
ENV AVA_API_URL=${AVA_API_URL}
# next/font downloads the Google Fonts at build time (network required).
RUN --mount=type=secret,id=ca,required=false \
    if [ -f /run/secrets/ca ]; then export NODE_EXTRA_CA_CERTS=/run/secrets/ca; fi \
 && pnpm build && pnpm prune --prod

FROM node:22-slim AS runtime
ENV NODE_ENV=production NEXT_TELEMETRY_DISABLED=1 PORT=3000 HOSTNAME=0.0.0.0
WORKDIR /web
COPY --from=build --chown=node:node /web ./
USER node
EXPOSE 3000
CMD ["node", "node_modules/next/dist/bin/next", "start", "-p", "3000"]
