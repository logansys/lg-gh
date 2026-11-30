#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if ! command -v pwsh >/dev/null 2>&1; then
  echo "需要 PowerShell 7 (pwsh)。macOS 可使用 brew install --cask powershell 安装。" >&2
  exit 2
fi

exec pwsh -NoProfile -File "$SCRIPT_DIR/Install-LoganClient.ps1" "$@"
