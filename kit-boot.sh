#!/bin/sh
# K.I.T. boot step for this OpenClaw gateway. Runs before the gateway starts, on every deploy and restart.
# 1. Keeps the OpenAI-compatible chat endpoint switched on. If this fails the gateway does not start (same as before).
# 2. Makes sure a text-only "kit" agent exists with every tool denied, so chats from K.I.T. can never run tools.
# 3. Writes what happened to memory/kit-gateway-boot.md in the agent workspace, so K.I.T. can read the result.
# Steps 2 and 3 never stop the gateway from starting.

openclaw config set gateway.http.endpoints.chatCompletions.enabled true --strict-json || exit 1

oc() { timeout 90 openclaw "$@" </dev/null 2>&1; }
has_kit() { timeout 90 openclaw config get agents.entries.kit --json </dev/null >/dev/null 2>&1; }
ws() { timeout 60 openclaw config get "$1" </dev/null 2>/dev/null | tail -n 1; }

LOG=/tmp/kit-gateway-boot.md
CFG="$(timeout 60 openclaw config file </dev/null 2>/dev/null | tail -n 1)"
case "$CFG" in "~"*) CFG="$HOME${CFG#"~"}" ;; esac
{
  echo "# K.I.T. gateway boot $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "user=$(id -un) home=$HOME state=${OPENCLAW_STATE_DIR:-unset} workspace=${OPENCLAW_WORKSPACE_DIR:-unset} config_env=${OPENCLAW_CONFIG_PATH:-unset} profile=${OPENCLAW_PROFILE:-unset}"
  echo "start command: $(printf '%s ' "$@" | sed -E 's/((token|password|secret|key)[^ =]*[ =]+)[^ ]+/\1***/Ig')"
  echo "config file: $CFG"
  ls -la "$CFG" 2>&1
  ls -la "$(dirname "$CFG")" 2>&1 | grep -i -E 'rejected|clobber' | tail -n 8
  echo "## validate"; oc config validate | tail -n 20
  echo "## agents before"; oc agents list | tail -n 25
  if ! has_kit; then
    echo "## agents add"
    oc agents add kit --workspace "${OPENCLAW_STATE_DIR:-$HOME/.openclaw}/workspace-kit" --non-interactive | tail -n 25
  fi
  if ! has_kit; then
    echo "## patch"
    printf '%s' '{"agents":{"entries":{"main":{"default":true},"kit":{"tools":{"deny":["*"]}}}}}' > /tmp/kit-agent.json
    oc config patch --file /tmp/kit-agent.json | tail -n 25
  fi
  echo "## deny all tools"; oc config set agents.entries.kit.tools.deny '["*"]' --strict-json | tail -n 15
  echo "## agents after"; oc agents list | tail -n 25
} > "$LOG" 2>&1
cat "$LOG"

# Copy the log into every workspace the main agent could be using, so the gateway's memory reader can return it.
for d in "$(ws agents.entries.main.workspace)" "$(ws agents.defaults.workspace)" "${OPENCLAW_WORKSPACE_DIR:-}" \
         "${OPENCLAW_STATE_DIR:-$HOME/.openclaw}/workspace" "$HOME/.openclaw/workspace" /data/workspace /data/.openclaw/workspace; do
  case "$d" in "~"*) d="$HOME${d#"~"}" ;; esac
  case "$d" in /*) [ -d "$d" ] && mkdir -p "$d/memory" 2>/dev/null && cp "$LOG" "$d/memory/kit-gateway-boot.md" 2>/dev/null ;; esac
done

exec "$@"
