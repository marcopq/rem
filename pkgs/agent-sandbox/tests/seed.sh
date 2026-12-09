# agent-sandbox-seed with several sandboxes starting together (T3's server and Antigravity).
set -euo pipefail
echo '{"model":"test","permissions":{"defaultMode":"auto"}}' >settings.json
echo '# instructions' >instructions.md
cat >config.json <<JSON
{"seed": {"claudeSettings": "$PWD/settings.json", "instructions": "$PWD/instructions.md",
  "antigravitySettings": "$PWD/settings.json"}}
JSON
export AGENT_SANDBOX_CONFIG=$PWD/config.json

# Seeds sharing one settings.json.new once failed (so their command never started) and left
# settings.json empty, on a fresh home and on one seeded before. Three at a time, many times.
for n in $(seq 20); do
  for fresh in true false; do
    export HOME=$PWD/home-$n-$fresh
    mkdir "$HOME"
    if [ "$fresh" = false ]; then agent-sandbox-seed true; fi
    pids=()
    for _ in 1 2 3; do
      agent-sandbox-seed true 2>/dev/null &
      pids+=($!)
    done
    for p in "${pids[@]}"; do wait "$p" || { echo "a seed failed in $HOME" >&2; exit 1; }; done
    for f in .claude/settings.json .gemini/antigravity-cli/settings.json; do
      jq -e '.permissions.defaultMode == "auto"' "$HOME/$f" >/dev/null ||
        { echo "$HOME/$f is broken" >&2; exit 1; }
    done
  done
done
