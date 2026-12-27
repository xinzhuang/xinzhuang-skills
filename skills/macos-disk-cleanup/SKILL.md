---
name: macos-disk-cleanup
description: Analyze and free disk space on macOS by finding and safely deleting waste — app logs, stale caches, superseded versions, updater leftovers, and dev tooling bloat. Use whenever the user mentions disk space, storage full, 存储空间, 清理磁盘, 磁盘空间不足, "System Data" / 系统数据 taking too much space, freeing up space, or asks what's using their disk — even if they just want to know what's taking up room.
---

# macOS Disk Cleanup

Free disk space on macOS through a disciplined investigate → tier → confirm → execute → verify loop. The core discipline: **never delete anything the user hasn't explicitly confirmed, and never touch data that only lives in one place.**

## Why this workflow exists

macOS's 存储空间 settings does not disclose what "系统数据" (System Data) actually contains — it's a catch-all for everything unattributable, and its numbers double-count. Guessing at it wastes effort and risks deleting real data. The only reliable method is measuring the filesystem directly with `du`, then classifying findings by deletion risk.

## Workflow

### Step 1 — Investigate (read-only)

Run the bundled scan script. It measures every hotspot discovered in real cleanups: snapshots, containers (chat apps dominate), Application Support, caches, dev tooling, duplicate versions.

```bash
bash scripts/scan-disk.sh          # standard scan
bash scripts/scan-disk.sh --deep   # adds Project/Work/Downloads/Documents (slower)
```

Run it with a generous timeout (`du` on a 300 GB home can take minutes). All commands are read-only; the script modifies nothing.

If finer granularity is needed on a specific path, drill down with `du -h -d <depth> <path> | sort -rh | head -N` — work top-down, one level at a time.

### Step 2 — Establish the facts for the user

Report before proposing:

- **Capacity / used / free** from `df -h /System/Volumes/Data`
- **Snapshot check**: `tmutil listlocalsnapshots /` — if snapshots exist, they're often the hidden culprit and `tmutil deletelocalsnapshots` reclaims space safely
- **Caveat honestly**: the System Data category is opaque; present measured directories, not Apple's bucket labels

### Step 3 — Classify findings into risk tiers

Present a tiered table. Every proposed deletion must land in one of these:

| Tier | Definition | Action |
|---|---|---|
| 1 | Pure generated waste: logs, temp files, `pending` update packages, installer leftovers (`*ShipIt*`, `*-updater`) | Safe; execute after user confirms |
| 2 | Superseded duplicates: old versions of extensions, runtimes, models | Verify nothing references the old version first (see Guardrails), then confirm |
| 3 | App-owned data: chat history, app VMs, browser profiles | **Never delete from the filesystem.** Direct the user to each app's own cleanup UI (设置 → 存储空间) |
| 4 | Dev tooling: container images, model blobs, package caches | Requires user judgment — these may be needed; offer commands, don't run them unilaterally |

### Step 4 — Pre-deletion guardrails

These checks prevent the mistakes that make cleanups destructive:

- **Running apps**: `pgrep -f "<app path>"` before touching anything an app owns (e.g. never edit `~/.vscode/extensions` while VS Code runs — it risks corrupting extension-host state). Blocked? Tell the user to quit the app themselves; don't kill it for them.
- **Version pins**: before removing any runtime version (node, python, SDK), search the user's project directories for pins (adjust roots to where the user keeps code, e.g. `~/code`, `~/dev`, `~/Work`): `find <project-roots> -maxdepth 3 \( -name .nvmrc -o -name .node-version -o -name .python-version \)` and check `.tool-versions`. A pin matching an "old" version means keep it.
- **Single copies**: if data exists only here (chat history, un-synced files), it is Tier 3 regardless of how it looks.
- **Regenerable ≠ free**: package caches (uv, pip, huggingface) are safe but will re-download; flag the tradeoff.

### Step 5 — Execute and verify

- Delete only what the user confirmed, in one batch, echoing each step
- Re-run `df -h /System/Volumes/Data` and report **before → after free space** and per-target verification (`du -sh` on each cleaned path)
- Report honestly: actual recovery often runs under the du estimate (APFS block overhead)

## Known hotspot map

Patterns that recur on developer Macs, with the risk tier for each. These are illustrative examples — always act on what the scan actually finds, not just this list:

| Path pattern | Typical cause | Tier |
|---|---|---|
| `~/Library/Containers/<chat-app>` (chat/messaging apps — can be tens of GB) | Message/attachment caches, multi-account data | 3 — in-app cleanup only |
| `<app sandbox VM bundles>` under Application Support | App-bundled sandbox VM images | 3 — deleting breaks/re-downloads; uninstall instead |
| Any `logs/` dir with hundreds of stale files (no log rotation) | Debug logging left running | 1 |
| App `tmp/` or capture-cache dirs | Temp files, screenshots, session captures | 1 |
| `~/Library/Caches/*ShipIt*`, `*-updater/pending` | Installer leftovers | 1 |
| `~/.vscode/extensions` with many version dirs per extension | VS Code fails to GC old versions | 2 — only while app is closed |
| `~/.local/share/fnm/node-versions/*`, `~/.nvm/versions/node/*` | Old Node versions | 2 — check `.nvmrc` pins first |
| Model caches: `~/.ollama/models`, `~/.cache/huggingface`, `~/.cache/modelscope` | LLM model blobs | 4 — `ollama rm` / delete unused |
| `~/.local/share/containers` (Podman), Docker's `Docker.raw` | VM disk with accumulated images | 4 — `podman system prune -a` / Docker Desktop cleanup |
| Package caches: `~/.cache/uv`, `~/.cache/pip`, etc. | Download caches | 4 — regenerable, will re-download |

macOS UI labels to reference when explaining to the user: 系统数据 (System Data), 文稿 (Documents), 应用程序 (Applications), 存储空间 (Storage / Settings → General → Storage).

## Report structure

Structure the final report as:

1. **Facts table**: capacity / used / free, snapshot status, home + Library totals
2. **Findings table**: location, size, what it is, risk tier
3. **Plan**: per tier, with estimated recovery per tier
4. **Explicit statement that nothing was deleted yet**
5. After execution: before → after free space, per-target verification

## Anti-patterns

- Deleting anything in Tier 3 from the filesystem — chat data loss is unrecoverable
- Touching extension/runtime directories while the owning app is running
- Trusting Apple's storage-category numbers — measure with `du` instead
- Killing a user's app to unblock cleanup — ask them to quit it
- Deleting the largest thing first — delete by risk tier, not by size
