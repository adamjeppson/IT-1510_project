#!/usr/bin/env bash
set -euo pipefail

# --- Configuration ---
BACKUP_ROOT="$HOME/test_back/test_dest"
SRC_SPEC="student@127.0.0.1:$HOME/test_back/test_source/"   # Loopback SSH target
LOG_TAG="backup_log"                           # Custom tag for journalctl -t

DEST_DIR="${BACKUP_ROOT}/backup0"
PREV_DIR="${BACKUP_ROOT}/backup1"
OLDEST_DIR="${BACKUP_ROOT}/backup9"

RSYNC_LOG="${DEST_DIR}/rsync-output.txt"
MANIFEST_NAME="checksums.sha256"
MANIFEST_PATH="${DEST_DIR}/${MANIFEST_NAME}"

mkdir -p "$BACKUP_ROOT"

start_time=$(date '+%F %T')
logger -t "$LOG_TAG" "Backup started at $start_time"

on_error() {
    local exit_code=$?
    local err_time
    err_time=$(date '+%F %T')
    logger -t "$LOG_TAG" "Backup failed (exit code $exit_code) at $err_time"
    if [ -d "$DEST_DIR" ]; then
        {
            echo "Backup result: FAILED (exit code $exit_code)"
            echo "Backup finished: $err_time"
        } >> "$RSYNC_LOG"
    fi
}
trap on_error ERR

# --- Task A: Rotate 10 backups (0-9) -> remove backup9, shift 8->9 down to 0->1 ---
if [ -d "$OLDEST_DIR" ]; then
    rm -rf "$OLDEST_DIR"
fi

for ((i = 8; i >= 0; i--)); do
    src_slot="${BACKUP_ROOT}/backup${i}"
    dst_slot="${BACKUP_ROOT}/backup$((i + 1))"
    if [ -d "$src_slot" ]; then
        mv "$src_slot" "$dst_slot"
    fi
done

# --- Task B: Prepare differential template using hard links from backup1 ---
if [ -d "$PREV_DIR" ]; then
    cp -al "$PREV_DIR" "$DEST_DIR"
else
    mkdir -p "$DEST_DIR"
fi

# Break any hard link to a prior log or checksum file before writing fresh ones
rm -f "$RSYNC_LOG" "$MANIFEST_PATH"

# --- Task C: Remote backup over SSH using rsync + --delete + start/end log ---
{
    echo "Backup started: $start_time"
    rsync -av -e "ssh" --delete --exclude='/rsync-output.txt' "$SRC_SPEC" "$DEST_DIR/" 2>&1
    echo "Backup result: SUCCESS"
    finish_time=$(date '+%F %T')
    echo "Backup finished: $finish_time"
} > "$RSYNC_LOG"

# --- Extra Feature: Create & verify SHA-256 checksums ---
(
    #generate checksums for all files in the backup directory, excluding the manifest and rsync log
    cd "$DEST_DIR"
    find . -type f ! -name "$MANIFEST_NAME" ! -name "$(basename "$RSYNC_LOG")" -exec sha256sum {} + > "$MANIFEST_NAME"
    
    #verify the checksums against the manifest file
    if sha256sum --check "$MANIFEST_NAME" > checksum-verify.txt 2>&1; then
        echo "Checksum verification status: PASSED" >> checksum-verify.txt
        logger -t "$LOG_TAG" "Checksum verification PASSED"
    else
        echo "Checksum verification status: FAILED" >> checksum-verify.txt
        logger -t "$LOG_TAG" "Checksum verification FAILED"
        exit 1
    fi
)

finish_time=$(date '+%F %T')
logger -t "$LOG_TAG" "Backup completed successfully at $finish_time"