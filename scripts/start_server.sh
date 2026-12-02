#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVER_PY="${SCRIPT_DIR}/balatro_coop_server.py"
PORT="${1:-47291}"
CHECKPOINT_FILE="${2:-${SCRIPT_DIR}/checkpoints.sqlite3}"

if ! command -v python3 >/dev/null 2>&1; then
  echo "[错误] 未找到 python3，请先安装 Python 3.10 或更高版本。"
  exit 1
fi

if ! python3 -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 10) else 1)'; then
  echo "[错误] 需要 Python 3.10 或更高版本，当前版本：$(python3 --version)"
  exit 1
fi

echo "=================================================="
echo "  Balatro Co-op 独立房间服 (Linux / macOS)"
echo "=================================================="
echo "监听地址 : 0.0.0.0:${PORT}"
echo "检查点库 : ${CHECKPOINT_FILE}"
echo "提示     : 请在防火墙/安全组放行 TCP ${PORT} 端口，双方在游戏内输入「服务器IP:${PORT}」加入。"
echo "=================================================="

exec python3 "${SERVER_PY}" --host 0.0.0.0 --port "${PORT}" --checkpoint-file "${CHECKPOINT_FILE}"
