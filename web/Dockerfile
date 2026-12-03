# Unprivileged Nginx: runs as UID 101 and listens on 8080 (no root needed)
FROM nginxinc/nginx-unprivileged:alpine
# (mainline: picks up NGINX security releases before the stable image)

# Apply Alpine security fixes, then drop back to the unprivileged nginx user
USER 0
RUN apk upgrade --no-cache
USER 101

# Rendered with envsubst at container start (only defined env vars are replaced)
COPY default.conf.template /etc/nginx/templates/default.conf.template
COPY index.html /usr/share/nginx/html/index.html

ENV API_UPSTREAM=api:3000 \
    APP_ENV=local

EXPOSE 8080

HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
  CMD ["wget", "-qO-", "http://127.0.0.1:8080/healthz"]
