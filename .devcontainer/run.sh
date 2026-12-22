#!/usr/bin/env bash
# One real run of the shipped Ara binary, driven through its own web UI,
# on a Codespace. Everything it produces is committed to this branch under
# demo/ so the run can be inspected from outside without an SSH channel.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
rm -rf demo/shots
mkdir -p demo/shots
LOG=demo/log.txt
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1
echo "=== run start $(date -u +%FT%TZ) ==="
echo "box: $(nproc) cpus, $(free -m | awk '/Mem:/{print $2}') MB ram, disk $(df -h /workspaces | awk 'NR==2{print $4}')"

mark_done () {
  echo "$1" > demo/DONE
  git config user.email "ara-demo@users.noreply.github.com"
  git config user.name "ara demo run"
  git add -A demo
  git commit -q -m "demo run: $1" || true
  git push -q origin "HEAD:${DEMO_BRANCH:-ara-demo}" || echo "push failed"
}
trap 'mark_done "aborted"' EXIT

if [ -f demo/DONE ]; then echo "already done: $(cat demo/DONE)"; trap - EXIT; exit 0; fi

# ---- the shipped artefact -------------------------------------------------
DATA=$(curl -fsS https://ara-ai-dev.github.io/ara-site/assets/data.js)
VER=$(printf '%s' "$DATA" | grep -o 'version: "[0-9.]*"' | head -1 | grep -o '[0-9][0-9.]*')
NAME=$(printf '%s' "$DATA" | grep -o 'ara-v[0-9.]*-linux-x86_64.tar.gz' | head -1)
SHA=$(printf '%s' "$DATA" | grep -o 'sha256: "[0-9a-f]*"' | head -1 | grep -o '[0-9a-f]\{64\}')
echo "site row: version $VER file $NAME sha256 $SHA"
mkdir -p demo/dl && cd demo/dl
curl -fsS -o "$NAME" "https://ara-ai-dev.github.io/ara-site/dl/$NAME"
echo "$SHA  $NAME" | sha256sum -c - || { echo "SHA MISMATCH"; exit 1; }
tar xzf "$NAME"
./ara version
cd "$ROOT"

# ---- install the way a user would ----------------------------------------
cd demo/dl && ./install.sh && cd "$ROOT"
export PATH="$HOME/.local/bin:$PATH"
export WORK="$HOME/work"
# the panes the run has to photograph (Tools, Add-ons, Permissions, Connections,
# Settings) are the developer view of the same product; a person picks it in
# Settings > Experience.
ara config set mode dev || true
# a 4-core box cannot finish a turn on the biggest model it will happily
# install: pin the 1.5B, which is the floor main asked for.
ara model install qwen2.5-1.5b || true
ara model use qwen2.5-1.5b || true
ara --version 2>/dev/null || true

# ---- the material the task works on --------------------------------------
mkdir -p "$HOME/work"
cat > "$HOME/work/meeting-1.txt" <<'EOF'
Weekly team meeting, Monday 21 December 2026.
Present: Ibrahim, Alaa, Nadia, Omar.
Decision: the 0.5.1 release moves to Tuesday because the Linux gate failed on a disk-full box.
Action: Nadia rewrites the release notes; Omar checks the Windows build under Wine.
EOF
cat > "$HOME/work/meeting-2.txt" <<'EOF'
Security review, Tuesday 22 December 2026.
Present: Ibrahim, Omar.
Finding: the audit log checkpoint is written before the record, so a crash can leave a checkpoint ahead of the chain.
Action: Ibrahim to change the order and add a test that kills the process between the two writes.
EOF
cat > "$HOME/work/meeting-3.txt" <<'EOF'
Site review, Tuesday 22 December 2026.
Present: Alaa, Nadia.
Decision: the site defaults to the app's midnight theme; the light theme is the app's paper theme with the app accent.
Action: Alaa removes the teal from the light theme and re-shoots the Arabic page.
EOF

# ---- browser automation ---------------------------------------------------
python3 -m pip install -q playwright || { echo "pip failed"; exit 1; }
python3 -m playwright install --with-deps chromium || { echo "chromium install failed"; exit 1; }

# ---- start the product ----------------------------------------------------
nohup ara ui --port 8787 --no-open > demo/ui.log 2>&1 &
for i in $(seq 1 60); do grep -q 'token' demo/ui.log && break; sleep 1; done
TOKEN=$(grep -o 't=[0-9a-f]*' demo/ui.log | head -1 | cut -d= -f2)
echo "ui token acquired: ${#TOKEN} chars"
[ -n "$TOKEN" ] || { echo "no token"; exit 1; }

python3 .devcontainer/driver.py "http://127.0.0.1:8787/?t=$TOKEN" demo/shots | tee -a "$LOG"
RC=$?

echo "=== ui log tail ==="
tail -20 demo/ui.log
echo "=== work dir after run ==="
ls -la "$HOME/work"
echo "=== audit ==="
ara audit --tail 40 || true
echo "=== sessions ==="
ara sessions || true
echo "=== sandbox ==="
ara sandbox || true
cp -r "$HOME/.local/share/ara" demo/ara-state 2>/dev/null || true
# the weights are 5 GB and prove nothing: keep them out of the artifact
rm -rf demo/ara-state/models demo/dl/*.tar.gz demo/dl/ara demo/dl/icons

trap - EXIT
mark_done "finished rc=$RC"
echo "=== run end $(date -u +%FT%TZ) ==="
