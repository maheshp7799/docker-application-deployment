# Unprivileged Nginx: runs as UID 101 and listens on 8080 (no root needed)
FROM nginxinc/nginx-unprivileged:1.27-alpine

# Rendered with envsubst at container start (only defined env vars are replaced)
COPY default.conf.template /etc/nginx/templates/default.conf.template
COPY index.html /usr/share/nginx/html/index.html

ENV API_UPSTREAM=api:3000 \
    APP_ENV=local

EXPOSE 8080

HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/healthz || exit 1
