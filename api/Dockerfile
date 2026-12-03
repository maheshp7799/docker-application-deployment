# ---- Stage 1: install production dependencies ----
FROM node:25-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

# ---- Stage 2: minimal runtime image ----
FROM node:25-alpine AS runtime
ENV NODE_ENV=production \
    PORT=3000
WORKDIR /app

# Apply Alpine security fixes and drop npm/npx/corepack/yarn: the app only needs
# the node binary at runtime, and the bundled npm ships its own vulnerable deps
RUN apk upgrade --no-cache \
 && rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx \
           /usr/local/bin/corepack /opt/yarn* /usr/local/bin/yarn /usr/local/bin/yarnpkg

COPY --from=deps --chown=node:node /app/node_modules ./node_modules
COPY --chown=node:node . .

# Never run the app as root (1000 = the "node" user in the official image)
USER 1000:1000

EXPOSE 3000

# busybox wget ships with alpine, so no extra packages are needed
HEALTHCHECK --interval=15s --timeout=3s --start-period=15s --retries=3 \
  CMD ["wget", "-qO-", "http://127.0.0.1:3000/health"]

CMD ["node", "server.js"]
