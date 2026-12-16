#!/bin/sh
set -e

APP_DIR="/var/www/sge_plus"

echo "[run-worker] Removing stale PID file if present..."
rm -f "$APP_DIR/tmp/pids/server.pid"

echo "[run-worker] Running schema and data migrations..."
bundle exec rails db:migrate:with_data

echo "[run-worker] Starting Solid Queue..."
exec bin/jobs
