#!/usr/bin/env bash
set -euo pipefail
export OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-/app/kit-openclaw.json}"
exec node openclaw.mjs gateway --bind lan --port "${PORT:-18789}"
