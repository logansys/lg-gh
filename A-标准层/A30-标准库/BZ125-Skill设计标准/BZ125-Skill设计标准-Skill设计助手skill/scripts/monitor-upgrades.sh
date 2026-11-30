#!/bin/bash
# SK1 monitor-upgrades.sh — Skill upgrade monitor (macOS/Linux)
# Usage: monitor-upgrades.sh [--report-only] [--auto-apply]
set -e

LOGAN_ROOT="${LOGAN_ROOT:-$(pwd)}"
CODEX_SKILLS="${HOME}/.codex/skills"
REPORT_ONLY=false; AUTO_APPLY=false

for arg in "$@"; do
    case $arg in
        --report-only) REPORT_ONLY=true ;;
        --auto-apply) AUTO_APPLY=true ;;
    esac
done

[ ! -d "$CODEX_SKILLS" ] && { echo "[FATAL] Codex skills not found: $CODEX_SKILLS"; exit 1; }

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
SUMMARY_DIR="$LOGAN_ROOT/$RUNTIME_REL/active/记录/Skill升级检查"
mkdir -p "$SUMMARY_DIR"

NOW=$(date "+%Y-%m-%d %H:%M")
REPORT="$SUMMARY_DIR/summary-$(date +%Y%m%d).md"
UPGRADES=0; WARNINGS=0

# Scan skills
skills=()
for d in "$CODEX_SKILLS"/*/; do
    [ ! -d "$d" ] && continue
    bn=$(basename "$d")
    [ "$bn" = ".system" ] && continue
    md="$d/SKILL.md"
    [ ! -f "$md" ] && continue
    
    name="$bn"
    source=$(grep -m1 'source:' "$md" 2>/dev/null | sed 's/.*"\(.*\)".*/\1/' || echo "unknown")
    version=$(grep -m1 'version:' "$md" 2>/dev/null | sed 's/.*"\(.*\)".*/\1/' || echo "0.0")
    status=$(grep -m1 'status:' "$md" 2>/dev/null | awk '{print $2}' || echo "unknown")
    deps=$(grep -m1 'depends_on:' "$md" 2>/dev/null | sed 's/.*\[\(.*\)\].*/\1/' | tr -d '"' || echo "")
    
    skills+=("$name|$source|$version|$status|$deps|$md")
done

# Count by source
market=0; github=0; logan=0
for s in "${skills[@]}"; do
    IFS='|' read -r name source version status deps mdf <<< "$s"
    case "$source" in
        codex-market:*) market=$((market+1)) ;;
        github:*) github=$((github+1)) ;;
        *) logan=$((logan+1)) ;;
    esac
done

# GitHub skills: check for updates
upgrade_items=""
warning_items=""
for s in "${skills[@]}"; do
    IFS='|' read -r name source version status deps mdf <<< "$s"
    [[ "$source" != github:* ]] && continue
    
    repo="${source#github:}"
    api_url="https://api.github.com/repos/${repo}/releases/latest"
    latest=$(curl -s "$api_url" 2>/dev/null | grep '"tag_name"' | head -1 | sed 's/.*"tag_name": "\(.*\)".*/\1/' | sed 's/^v//')
    
    if [ -n "$latest" ] && [ "$latest" != "$version" ]; then
        upgrade_items+="| $name | github-release | $version | $latest | medium |"$'\n'
        UPGRADES=$((UPGRADES+1))
        
        # Per-skill report
        logan_dir=$(find "$LOGAN_ROOT/A-标准层/A30-标准库" -maxdepth 3 -type d -name "*${name}*" 2>/dev/null | head -1)
        if [ -n "$logan_dir" ]; then
            evo_dir="${logan_dir}/$(basename "$logan_dir" | cut -c1-5)-30-进化记录"
            mkdir -p "$evo_dir"
            cat > "$evo_dir/upgrade-$(date +%Y%m%d-%H%M).md" <<EOF
---
skill: "$name"
type: "upgrade-detected"
current_version: "$version"
latest_version: "$latest"
upgrade_type: "github-release"
risk: "medium"
detected: "$NOW"
---
# Skill升级检测: $name
当前版本: $version -> 新版本: $latest
类型: github-release | 风险: medium
EOF
        fi
    fi
done

# Logan skills: check A-layer dependency changes
for s in "${skills[@]}"; do
    IFS='|' read -r name source version status deps mdf <<< "$s"
    [[ "$source" == "codex-market:"* ]] && continue
    [[ "$source" == "github:"* ]] && continue
    [ -z "$deps" ] && continue
    
    IFS=',' read -ra dep_arr <<< "$deps"
    for dep in "${dep_arr[@]}"; do
        dep=$(echo "$dep" | xargs)
        [ -z "$dep" ] && continue
        
        if echo "$dep" | grep -qi '^a\d{4}'; then
            std_dir=$(find "$LOGAN_ROOT/A-标准层" -type d -name "${dep}*" 2>/dev/null | head -1)
            [ -z "$std_dir" ] && continue
            
            std_md=$(find "$std_dir" -maxdepth 2 -name "*.md" 2>/dev/null | head -1)
            [ -z "$std_md" ] && continue
            
            std_ver=$(grep -m1 'version:' "$std_md" 2>/dev/null | sed 's/.*"\(.*\)".*/\1/' || echo "?")
            
            dep_file="$SUMMARY_DIR/deps-${name}.json"
            old_ver="?"
            [ -f "$dep_file" ] && old_ver=$(grep -o '"stdVersion":"[^"]*"' "$dep_file" 2>/dev/null | sed 's/.*"\(.*\)".*/\1/' || echo "?")
            
            if [ "$old_ver" != "$std_ver" ] && [ "$old_ver" != "?" ]; then
                upgrade_items+="| $name | dependency-change | $version | ${version}+${dep} | low |"$'\n'
                UPGRADES=$((UPGRADES+1))
            fi
            
            # Save dep state
            cat > "$dep_file" <<EOF
{"skill":"$name","dep":"$dep","stdVersion":"$std_ver","stdUpdated":"$NOW","checked":"$NOW"}
EOF
        fi
    done
done

# Generate report
cat > "$REPORT" <<HEAD
---
title: "Skill升级报告"
date: "$NOW"
type: "upgrade-report"
source: "SK1-monitor-upgrades"
---
# Skill 升级报告 — $(date +%Y-%m-%d)
## 概览
- 扫描 Skill 总数: ${#skills[@]}
- 发现可升级: $UPGRADES
- 警告: $WARNINGS
## 来源分布
| 来源 | 数量 |
|------|------|
| Codex 内置市场 | $market |
| GitHub 外源 | $github |
| Logan 自建 | $logan |
## 可升级项
$([ $UPGRADES -eq 0 ] && echo "无可用升级。" || echo "| Skill | 类型 | 当前版本 | 新版本 | 风险 |")
$([ $UPGRADES -gt 0 ] && echo "|-------|------|---------|--------|------|")
$upgrade_items
## 信息
- 扫描时间: $NOW
- 平台: $(uname -s)
---
HEAD

echo "========================================"
echo " Skill Upgrade Monitor"
echo "========================================"
echo " Scanned : ${#skills[@]} skills"
echo " Upgrades: $UPGRADES"
echo " Warnings: $WARNINGS"
echo " Report  : $REPORT"
echo "========================================"
