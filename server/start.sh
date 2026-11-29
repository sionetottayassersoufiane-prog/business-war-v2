#!/bin/sh
set -eu
mkdir -p "$DATA_DIR"
if [ "$(id -u)" -eq 0 ]; then
  chown node:node "$DATA_DIR"
  exec gosu node "$@"
fi
exec "$@"
