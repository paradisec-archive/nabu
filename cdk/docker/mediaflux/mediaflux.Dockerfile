# Build from the repo root, so the lockfile is in the context:
# docker build -f cdk/docker/mediaflux/mediaflux.Dockerfile .

FROM node:lts-slim AS build

WORKDIR /repo

COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY cdk/docker/mediaflux/package.json cdk/docker/mediaflux/

RUN npm install -g "$(node -p 'require("./package.json").packageManager')"

# deploy accepts a stale lockfile, so the frozen install has to come first
RUN pnpm install --prod --frozen-lockfile --filter mediaflux-archive \
  && pnpm --filter mediaflux-archive deploy --prod /deploy

FROM node:lts-slim

ARG MF_CLIENT_VERSION=0.8.6
ARG MF_CLIENT_URL=https://gitlab.unimelb.edu.au/resplat-mediaflux/releases/raw/master/mediaflux/unimelb-mf-clients-${MF_CLIENT_VERSION}-linux-x64.tar.gz

RUN apt-get update && apt-get install --no-install-recommends -y \
  wget ca-certificates \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Download and set up MediaFlux client
RUN wget -q "$MF_CLIENT_URL" \
  && tar -xzf "unimelb-mf-clients-${MF_CLIENT_VERSION}-linux-x64.tar.gz" \
  && rm "unimelb-mf-clients-${MF_CLIENT_VERSION}-linux-x64.tar.gz" \
  && mv ./* mf

# The bundled JRE derives its filesystem path encoding (sun.jnu.encoding) from the
# locale; without this, non-ASCII filenames throw InvalidPathException and whole
# check batches are silently skipped.
ENV LANG=C.UTF-8 LC_ALL=C.UTF-8

# NOTE: https://gitlab.unimelb.edu.au/resplat-mediaflux/unimelb-mf-clients/-/blob/master/README.md#system-environment-variables
ENV MFLUX_HOST=mediaflux.researchsoftware.unimelb.edu.au
ENV MFLUX_PORT=443
ENV MFLUX_DOMAIN=local
ENV MFLUX_TRANSPORT=https

COPY --from=build /deploy/node_modules /app/node_modules
COPY cdk/docker/mediaflux/package.json cdk/docker/mediaflux/archive.ts cdk/docker/mediaflux/inventory.ts /app/

CMD ["node", "/app/archive.ts"]
