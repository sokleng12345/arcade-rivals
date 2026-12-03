#!/usr/bin/env bash
set -euo pipefail

godot --headless -- --server-ws=24780 &
game_pid=$!
caddy run --config /etc/caddy/Caddyfile --adapter caddyfile &
proxy_pid=$!

stop_children() {
	kill "$game_pid" "$proxy_pid" 2>/dev/null || true
	wait "$game_pid" "$proxy_pid" 2>/dev/null || true
}
trap stop_children EXIT
trap 'exit 0' TERM INT

# Exit promptly if either half of the service fails so the host can restart it.
wait -n "$game_pid" "$proxy_pid"
