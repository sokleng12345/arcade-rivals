FROM caddy:2.10.2-alpine AS proxy

FROM debian:bookworm-slim AS engine
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl unzip \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /tmp/godot
RUN curl --fail --silent --show-error --location --retry 3 \
    https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip \
    -o godot.zip \
    && echo '9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65  godot.zip' | sha512sum --check \
    && unzip -q godot.zip \
    && install -m 755 Godot_v4.7.2-stable_linux.x86_64 /usr/local/bin/godot

FROM debian:bookworm-slim
COPY --from=engine /usr/local/bin/godot /usr/local/bin/godot
COPY --from=proxy /usr/bin/caddy /usr/bin/caddy
RUN install -m 755 /usr/bin/caddy /usr/bin/caddy.clean && mv -f /usr/bin/caddy.clean /usr/bin/caddy
WORKDIR /game
ENV HOME=/game \
    XDG_DATA_HOME=/game/.local/share \
    XDG_CONFIG_HOME=/game/.config \
    XDG_CACHE_HOME=/game/.cache \
    GODOT_SILENCE_ROOT_WARNING=1
COPY --chown=10001:10001 . /game
RUN install -D -m 644 deployment/Caddyfile /etc/caddy/Caddyfile \
    && install -m 755 deployment/start-websocket.sh /usr/local/bin/start-websocket \
    && chown 10001:10001 /game
USER 10001:10001
RUN godot --headless --editor --import --quit
ENV PORT=10000
EXPOSE 10000
CMD ["/usr/local/bin/start-websocket"]
