#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${PRLAPP_CONFIG:-$SCRIPT_DIR/config.sh}"
if [[ ! -f "$CONFIG_FILE" ]]; then
  CONFIG_FILE="$SCRIPT_DIR/config.example.sh"
fi

DEFAULT_VM="macOS"
DEFAULT_SNAPSHOT_NAME="分发版"
DEFAULT_SHARED_HOME="/Volumes/My Shared Files/Home"
DEFAULT_FOLDERS=("Downloads" "AppData" "Documents")

if [[ -f "$CONFIG_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$CONFIG_FILE"
fi

VM="${PRLAPP_VM:-$DEFAULT_VM}"
DEFAULT_SNAPSHOT_NAME="${PRLAPP_SNAPSHOT_NAME:-$DEFAULT_SNAPSHOT_NAME}"
SHARED_HOME="${PRLAPP_SHARED_HOME:-$DEFAULT_SHARED_HOME}"
if [[ ${#PRLAPP_DEFAULT_FOLDERS[@]:-0} -gt 0 ]]; then
  DEFAULT_FOLDERS=("${PRLAPP_DEFAULT_FOLDERS[@]}")
fi

usage() {
  echo "Usage:" >&2
  echo "  ./prlapp.sh <app-name>" >&2
  echo "  ./prlapp.sh <snapshot-name> <folder-name> <app-name>" >&2
  echo "Examples:" >&2
  echo "  ./prlapp.sh AutoSend.app" >&2
  echo "  ./prlapp.sh 分发版 Downloads AutoSend.app" >&2
  echo "Config: $CONFIG_FILE" >&2
}

case $# in
  1)
    SNAPSHOT_NAME="$DEFAULT_SNAPSHOT_NAME"
    APP="$1"
    SOURCE_DIRS=("${DEFAULT_FOLDERS[@]}")
    ;;
  3)
    SNAPSHOT_NAME="$1"
    APP="$3"
    SOURCE_DIRS=("$2")
    ;;
  *)
    usage
    exit 1
    ;;
esac

[[ "$APP" != *.app ]] && APP="${APP}.app"

command -v prlctl >/dev/null || { echo "prlctl not found" >&2; exit 1; }

TMP1=$(mktemp /tmp/prl_snap.XXXXXX)
TMP2=$(mktemp /tmp/prl_pt.XXXXXX)
cleanup() {
  rm -f "$TMP1" "$TMP2"
}
trap cleanup EXIT

prlctl snapshot-list "$VM" > "$TMP1" 2>/dev/null
cat "$TMP1"

echo ""
echo "=== Looking up '$SNAPSHOT_NAME' ==="
SNAPSHOT_ID=""
while read -r id; do
  name=$(prlctl snapshot-list "$VM" --id "$id" 2>/dev/null | grep "^Name:" | sed 's/^Name:[[:space:]]*//')
  echo "  $id  $name"
  [[ "$name" == "$SNAPSHOT_NAME" ]] && SNAPSHOT_ID="$id"
done < <(grep -oE '\{[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\}' "$TMP1" | sort -u)

[[ -z "$SNAPSHOT_ID" ]] && { echo "Snapshot not found: $SNAPSHOT_NAME" >&2; exit 1; }
echo "Matched: $SNAPSHOT_ID"

echo ""
echo "=== Resume to snapshot ==="
prlctl snapshot-switch "$VM" --id "$SNAPSHOT_ID"
echo "OK"

prlctl exec "$VM" true >/dev/null 2>&1 || prlctl start "$VM" >/dev/null 2>&1 || true

echo ""
echo "=== Waiting Parallels Tools ==="
i=0
pt_ready=0
while [ "$i" -lt 30 ]; do
  i=$((i + 1))
  prlctl exec "$VM" echo PT_READY > "$TMP2" 2>/dev/null || true
  if grep -q PT_READY "$TMP2" 2>/dev/null; then
    echo "Ready (poll $i)"
    pt_ready=1
    break
  fi
  echo "  poll $i ..."
  sleep 5
done

[[ "$pt_ready" -eq 1 ]] || { echo "Parallels Tools not ready after waiting" >&2; exit 1; }

echo ""
echo "=== Copy + Open ==="
SOURCE_DIRS_B64=$(printf '%s\n' "${SOURCE_DIRS[@]}" | base64)
SHARED_HOME_B64=$(printf '%s' "$SHARED_HOME" | base64)
APP_B64=$(printf '%s' "$APP" | base64)
prlctl exec "$VM" --current-user env SOURCE_DIRS_B64="$SOURCE_DIRS_B64" SHARED_HOME_B64="$SHARED_HOME_B64" APP_B64="$APP_B64" bash -s << 'VMEOF'
set -euo pipefail
SOURCE_DIRS=$(printf '%s' "$SOURCE_DIRS_B64" | base64 --decode)
SHARED_HOME=$(printf '%s' "$SHARED_HOME_B64" | base64 --decode)
APP=$(printf '%s' "$APP_B64" | base64 --decode)
DST="/Applications/$APP"
SRC_APP=""

find_source_app() {
  local src_dir=""
  local candidate_dir=""
  local candidate_app=""

  while IFS= read -r src_dir; do
    [[ -z "$src_dir" ]] && continue
    if [[ "$src_dir" = /* ]]; then
      candidate_dir="$src_dir"
    else
      candidate_dir="$SHARED_HOME/$src_dir"
    fi

    candidate_app="$candidate_dir/$APP"
    if [[ -e "$candidate_app" ]]; then
      SRC_APP="$candidate_app"
      return 0
    fi
  done <<< "$SOURCE_DIRS"

  return 1
}

for _ in 1 2 3 4 5 6; do
  find_source_app && break
  sleep 2
done

echo "Source: $SRC_APP"
if [[ -z "$SRC_APP" ]]; then
  echo "NOT FOUND: $APP" >&2
  echo "Searched:" >&2
  while IFS= read -r src_dir; do
    [[ -z "$src_dir" ]] && continue
    if [[ "$src_dir" = /* ]]; then
      echo "  $src_dir/$APP" >&2
    else
      echo "  $SHARED_HOME/$src_dir/$APP" >&2
    fi
  done <<< "$SOURCE_DIRS"
  exit 1
fi

ls -ld "$SRC_APP"
[ -e "$DST" ] && rm -rf "$DST"
ditto "$SRC_APP" "$DST"
echo "COPIED to $DST"

ls -ld "$DST"
xattr -rd com.apple.quarantine "$DST" 2>/dev/null || true

if open "$DST"; then
  echo "Opened $DST via open"
else
  APP_BIN=$(defaults read "$DST/Contents/Info" CFBundleExecutable 2>/dev/null || true)
  if [[ -z "$APP_BIN" ]]; then
    APP_BIN=$(basename "$APP" .app)
  fi
  "$DST/Contents/MacOS/$APP_BIN" >/tmp/"$APP_BIN".log 2>&1 &
  echo "Opened $DST via direct executable: $APP_BIN"
fi
echo DONE
VMEOF

echo "=== ALL DONE ==="
