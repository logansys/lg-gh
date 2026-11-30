#!/bin/bash
# SK110 guard.sh v1.9 — Logan file system guard (macOS/Linux)
# Usage: guard.sh {preflight|enforce-encoding|audit|scan-duplicates|relink} [args]
set -e

LOGAN_ROOT="${LOGAN_ROOT:-$(pwd)}"
BINDING="$LOGAN_ROOT/K-事项层/K20-事项注册/实例启动绑定.json"
if [ ! -f "$BINDING" ]; then
    echo "[FATAL] runtime_management binding missing: $BINDING" >&2
    exit 1
fi
PYTHON_BIN="${PYTHON_BIN:-python3}"
RUNTIME_REL=$("$PYTHON_BIN" -c 'import json,sys; print(json.load(open(sys.argv[1],encoding="utf-8"))["roles"]["runtime_management"]["content_root"])' "$BINDING" 2>/dev/null) || {
    echo "[FATAL] runtime_management.content_root cannot be resolved" >&2
    exit 1
}
LOG_DIR="$LOGAN_ROOT/$RUNTIME_REL/active/记录/操作日志"
ACTION="${1:-}"
TARGET="${2:-}"
OLD_PATH="${3:-}"
NEW_PATH="${4:-}"
OP_TYPE="${5:-}"
AGENT="${6:-unknown}"

mkdir -p "$LOG_DIR"

write_log() {
    local level="$1" msg="$2" detail="${3:-}"
    local ts=$(date "+%Y-%m-%d %H:%M:%S")
    local log="$LOG_DIR/guard-$(date +%Y%m%d).md"
    printf "\n---\n**[%s]** %s | %s\n%s\n" "$level" "$ts" "$msg" "$detail" >> "$log"
}

check_bom() {
    local f="$1"
    [ ! -f "$f" ] && return 1
    local bom=$(xxd -p -l 3 "$f" 2>/dev/null)
    [ "$bom" = "efbbbf" ]
}

find_dupes() {
    local dir="$1" prefix="$2"
    find "$dir" -maxdepth 1 -type d -name "${prefix}*" 2>/dev/null | while read d; do
        basename "$d"
    done | grep -oP "^${prefix}\d+" | sort | uniq -d
}

case "$ACTION" in
preflight)
    echo "SK110: preflight — $TARGET"
    if [ "$OP_TYPE" = "create_directory" ] && [ -n "$TARGET" ]; then
        parent=$(dirname "$TARGET")
        dname=$(basename "$TARGET")
        if echo "$dname" | grep -qP '^([A-Z]+)(\d+)-'; then
            prefix=$(echo "$dname" | grep -oP '^[A-Z]+')
            dupes=$(find_dupes "$parent" "$prefix")
            if [ -n "$dupes" ]; then
                echo "[BLOCKED] Duplicate IDs: $dupes"
                exit 1
            fi
            echo "[OK] preflight passed: $dname"
        fi
    fi
    ;;

enforce-encoding)
    if [ -z "$TARGET" ] || [ ! -f "$TARGET" ]; then
        echo "Target not found: $TARGET"
        exit 1
    fi
    if check_bom "$TARGET"; then
        echo "[OK] UTF-8 BOM present: $TARGET"
    else
        printf '\xEF\xBB\xBF' | cat - "$TARGET" > "${TARGET}.tmp" && mv "${TARGET}.tmp" "$TARGET"
        echo "[FIXED] BOM added: $TARGET"
        write_log "FIX" "BOM added" "$TARGET"
    fi
    ;;

audit)
    echo "SK110: audit — $TARGET"
    issues=0
    if echo "$TARGET" | grep -q '\.md$'; then
        if ! check_bom "$TARGET"; then
            echo "  [FAIL] Missing UTF-8 BOM"
            issues=$((issues+1))
        else
            echo "  [OK] UTF-8 BOM"
        fi
    fi
    dname=$(basename "$TARGET")
    if echo "$dname" | grep -q '^SK'; then
        if ! echo "$dname" | grep -qP '^SK\d+-.+'; then
            echo "  [FAIL] Naming non-compliant"
            issues=$((issues+1))
        else
            echo "  [OK] Naming compliant"
        fi
    fi
    if [ $issues -gt 0 ]; then
        echo "[FAIL] $issues issue(s)"
        exit 1
    fi
    echo "[OK] Audit passed"
    ;;

scan-duplicates)
    echo "SK110: scanning duplicates..."
    total=0
    for dir in "A-标准层" "K-事项层"; do
        if [ -d "$LOGAN_ROOT/$dir" ]; then
            find "$LOGAN_ROOT/$dir" -maxdepth 2 -type d | while read d; do
                bn=$(basename "$d")
                if echo "$bn" | grep -qP '^(BZ|LS|SX|SK|NL|MB)\d+'; then
                    prefix=$(echo "$bn" | grep -oP '^(BZ|LS|SX|SK|NL|MB)\d+')
                    pdir=$(dirname "$d")
                    dupes=$(find "$pdir" -maxdepth 1 -type d -name "${prefix}*" | wc -l)
                    if [ "$dupes" -gt 1 ]; then
                        echo "  [DUPE] $bn in $pdir"
                    fi
                fi
            done
        fi
    done
    echo "[OK] Scan complete"
    ;;

relink)
    echo "SK110: relink — $OLD_PATH -> $NEW_PATH"
    if [ -z "$OLD_PATH" ] || [ -z "$NEW_PATH" ]; then
        echo "Usage: guard.sh relink <old> <new>"
        exit 1
    fi
    find "$LOGAN_ROOT" -name "*.md" -not -path "*/.git/*" | while read f; do
        if grep -q "$OLD_PATH" "$f" 2>/dev/null; then
            sed -i '' "s|$OLD_PATH|$NEW_PATH|g" "$f" 2>/dev/null || sed -i "s|$OLD_PATH|$NEW_PATH|g" "$f"
            echo "  [UPDATED] $f"
        fi
    done
    write_log "INFO" "Relink" "$OLD_PATH -> $NEW_PATH"
    ;;

*)
    echo "SK110 guard.sh — Logan file system guard"
    echo "  preflight <path> [op_type]  — pre-flight check"
    echo "  enforce-encoding <file>     — ensure UTF-8 BOM"
    echo "  audit <path>                — compliance audit"
    echo "  scan-duplicates              — find duplicate IDs"
    echo "  relink <old> <new>           — update path references"
    ;;
esac
