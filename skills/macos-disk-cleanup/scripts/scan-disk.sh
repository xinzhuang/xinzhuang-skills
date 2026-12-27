#!/usr/bin/env bash
# macOS disk investigation — READ ONLY. Measures where space goes; deletes nothing.
# Usage: scan-disk.sh [--deep] [dir ...]
# --deep adds du scans of common project/doc dirs (slow on large dirs).
# Extra dirs can be passed as arguments.

set -u

echo "===== 1. Disk capacity & free space ====="
df -h / /System/Volumes/Data 2>/dev/null
diskutil info / 2>/dev/null | grep -Ei "volume name|container free space|free space"

echo ""
echo "===== 2. Local Time Machine snapshots (bloat source) ====="
tmutil listlocalsnapshots / 2>&1

echo ""
echo "===== 3. System-level dirs (swap is normal, not reclaimable) ====="
du -sh /private/var/vm /private/var/folders /Library/Caches /Library/Logs 2>/dev/null
du -sh "$HOME/.Trash" 2>/dev/null

echo ""
echo "===== 4. Home top-level (largest first) ====="
du -h -d 1 "$HOME" 2>/dev/null | sort -rh | head -35

echo ""
echo "===== 5. ~/Library breakdown ====="
du -h -d 1 "$HOME/Library" 2>/dev/null | sort -rh | head -20

echo ""
echo "===== 6. App containers (chat apps usually dominate) ====="
du -h -d 1 "$HOME/Library/Containers" 2>/dev/null | sort -rh | head -12

echo ""
echo "===== 7. Application Support ====="
du -h -d 1 "$HOME/Library/Application Support" 2>/dev/null | sort -rh | head -20

echo ""
echo "===== 8. User caches ====="
du -h -d 1 "$HOME/Library/Caches" 2>/dev/null | sort -rh | head -15
du -h -d 1 "$HOME/.cache" 2>/dev/null | sort -rh | head -15

echo ""
echo "===== 9. Dev tooling hotspots ====="
du -sh "$HOME"/.ollama "$HOME"/.local/share/containers "$HOME"/.docker \
       "$HOME"/.vscode/extensions "$HOME"/.local/share/fnm/node-versions/*/* 2>/dev/null | sort -rh | head -12
echo "-- node version managers --"
ls "$HOME/.local/share/fnm/node-versions" 2>/dev/null
ls "$HOME/.nvm/versions/node" 2>/dev/null
echo "-- active node --"
node --version 2>/dev/null || echo "node not on PATH"
echo "-- extension version duplicates (count per extension id) --"
ls "$HOME/.vscode/extensions" 2>/dev/null | grep -v '\.obsolete' | \
  sed -E 's/-[0-9][0-9.]*-.*$//; s/-[0-9][0-9.]*$//' | sort | uniq -c | sort -rn | head -12

echo ""
echo "===== 10. Trash ====="
du -sh "$HOME/.Trash" 2>/dev/null

if [ "${1:-}" = "--deep" ]; then
  echo ""
  echo "===== 11. DEEP: documents/project dirs ====="
  # Scan common project roots if they exist, plus any dirs passed as extra args.
  shift
  deep_dirs=()
  for d in "$HOME/code" "$HOME/dev" "$HOME/projects" "$HOME/Projects" \
           "$HOME/Work" "$HOME/Downloads" "$HOME/Documents" "$@"; do
    [ -d "$d" ] && deep_dirs+=("$d")
  done
  for d in "${deep_dirs[@]}"; do
    echo "-- $d --"
    du -h -d 1 "$d" 2>/dev/null | sort -rh | head -12
  done
fi

echo ""
echo "Scan complete. No files were modified."
