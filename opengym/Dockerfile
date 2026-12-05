# Wraps openGym's published images (api, web, mcp) plus Tailscale in one Home Assistant add-on.
# No openGym code or exercise media is copied into this repository: Home Assistant pulls the
# upstream images on the device and this file only rearranges them.
ARG OPENGYM_VERSION=1.4.6

# Render upstream's own nginx config inside the web image, where its CSP (with the per-release
# script hash) is in the environment. One change: listen on loopback only, because the two
# front doors (ingress and Funnel) are served by front.js in front of it.
FROM ghcr.io/duartesantos8/opengym-web:${OPENGYM_VERSION} AS web
USER root
ENV NGINX_PORT=8080 BACKEND=127.0.0.1 PORT=3000 BASE_PATH="" MCP_BACKEND=127.0.0.1 MCP_PORT=3100
RUN set -eu; t=/etc/nginx/templates/default.conf.template; \
    grep -q '^    listen ${NGINX_PORT};$' "$t"; \
    sed -e 's/^    listen ${NGINX_PORT};$/    listen 127.0.0.1:8080;/' "$t" \
      | envsubst "$(printf '${%s} ' $(grep -o '\${[A-Z_]*}' "$t" | tr -d '${}' | sort -u))" \
      > /opengym.conf; \
    grep -q 'listen 127.0.0.1:8080;' /opengym.conf; \
    ! grep -q '\${' /opengym.conf

FROM ghcr.io/duartesantos8/opengym-mcp:${OPENGYM_VERSION} AS mcp

FROM ghcr.io/duartesantos8/opengym-api:${OPENGYM_VERSION}
ARG BUILD_VERSION=dev
ARG BUILD_ARCH=amd64
# Tailscale's own static build: Alpine's package lags behind Tailscale's security releases.
ARG TAILSCALE_VERSION=1.106.4
LABEL io.hass.version="${BUILD_VERSION}" io.hass.type="addon" io.hass.arch="aarch64|amd64"
RUN apk add --no-cache nginx jq tar curl \
 && case "$BUILD_ARCH" in aarch64) a=arm64;; *) a=amd64;; esac \
 && curl -fsSL "https://pkgs.tailscale.com/stable/tailscale_${TAILSCALE_VERSION}_${a}.tgz" | tar xz -C /tmp \
 && mv /tmp/tailscale_*/tailscale /tmp/tailscale_*/tailscaled /usr/local/bin/ && rm -rf /tmp/tailscale_* \
 && tailscale version \
 && ln -sf /dev/null /var/log/nginx/access.log && ln -sf /dev/stderr /var/log/nginx/error.log
COPY --from=web /usr/share/nginx/html /usr/share/nginx/html
# The MCP server imports ../frontend and ../api by relative path, so keep its /app tree whole.
COPY --from=mcp /app /opt/mcp
COPY --from=web /opengym.conf /etc/nginx/http.d/default.conf
COPY rootfs/ /
RUN chmod +x /opt/addon/run.sh /opt/addon/backup.sh /opt/addon/ts-update.sh \
 && node --check /opt/addon/front.js \
 && nginx -t
ENV DATA_DIR=/data/opengym PORT=3000 TRUST_PROXY=1 RP_NAME=openGym
CMD ["/opt/addon/run.sh"]
