#!/usr/bin/env bash
# pi-break-armor 一键安装 —— 把「无限N代」破甲扩展装进 Pi
# （Windows 用同目录的 install.ps1；JSON 逻辑两者共用 install-helpers.cjs）
#
# 用法（任意机器）：
#   git clone https://github.com/jimohuaxue/pi-break-armor /tmp/pba && bash /tmp/pba/install.sh
#   # 在仓库目录里也可以直接：bash install.sh
#
# 可选参数/环境变量：
#   --gateway URL           顺带把 OpenAI 兼容网关（如 magpie）写进 models.json
#                           （provider id 默认 magpie-catapi，可用 PBA_PROVIDER 覆盖）
#   PBA_API_KEY=sk-...      --gateway 模式必需：Authorization: Bearer <key> 的那个 key
#   PBA_DEFAULT_MODEL=...   --gateway 模式顺带设的默认模型 id（可选，需存在于网关列表）
#   PI_CODING_AGENT_DIR=... Pi 的 agent 目录（默认 ~/.pi/agent，与 pi 自身同名；PI_AGENT_DIR 亦可）
set -euo pipefail

NAME="pi-break-armor"
PI_AGENT_DIR="${PI_CODING_AGENT_DIR:-${PI_AGENT_DIR:-$HOME/.pi/agent}}"
DEST="$PI_AGENT_DIR/extensions/$NAME"
REPO_HTTPS="https://github.com/jimohuaxue/pi-break-armor.git"

die() { echo "错误: $*" >&2; exit 1; }

# ---- 参数 ----
GATEWAY=""
while [ $# -gt 0 ]; do
  case "$1" in
    --gateway) GATEWAY="${2:?--gateway 后面要跟 URL}"; shift 2 ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) die "未知参数: $1（-h 看用法）" ;;
  esac
done

# ---- 前置检查 ----
command -v node >/dev/null 2>&1 || die "需要 node（Pi 自身要求 Node >= 22）"
command -v pi   >/dev/null 2>&1 || echo "提示: 没找到 pi 命令，装完扩展后请自行确认 Pi 已安装" >&2

# ---- 取源码：就地运行 或 clone（兼容 curl | bash 这种 stdin 执行，BASH_SOURCE 可能为空）----
SCRIPT_DIR=""
src_file="${BASH_SOURCE[0]:-$0}"
case "$src_file" in */*) SCRIPT_DIR="$(cd "$(dirname "$src_file")" 2>/dev/null || true)" ;; esac
SRC="$SCRIPT_DIR"
if [ -z "$SRC" ] || [ ! -f "$SRC/index.ts" ]; then
  TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
  echo "clone $REPO_HTTPS ..."
  git clone --depth 1 "$REPO_HTTPS" "$TMP/$NAME" 2>/dev/null || {
    command -v gh >/dev/null 2>&1 || die "私有仓库且 git 匿名拉取失败：请装 gh 或配好 SSH key"
    gh repo clone jimohuaxue/pi-break-armor "$TMP/$NAME" >/dev/null
  }
  SRC="$TMP/$NAME"
fi

# ---- 拷扩展 ----
mkdir -p "$PI_AGENT_DIR/extensions"
rm -rf "$DEST"
cp -a "$SRC/." "$DEST/"
rm -rf "$DEST/.git"
echo "扩展已装到: $DEST"

# ---- 注册进 settings.json（按 basename 去重，重复安装不叠加）----
node "$SRC/install-helpers.cjs" register "$PI_AGENT_DIR/settings.json" "$DEST"

# ---- 可选：写网关模型 ----
if [ -n "$GATEWAY" ]; then
  KEY="${PBA_API_KEY:?--gateway 需要环境变量 PBA_API_KEY 提供网关 key}"
  PROVIDER="${PBA_PROVIDER:-magpie-catapi}"
  node "$SRC/install-helpers.cjs" gateway \
    "$PI_AGENT_DIR/models.json" "$PI_AGENT_DIR/settings.json" \
    "$GATEWAY" "$KEY" "$PROVIDER" "${PBA_DEFAULT_MODEL:-}"
fi

# ---- 本地代理绕行提醒（可无脑忽略） ----
if [ -n "${HTTP_PROXY:-}${http_proxy:-}" ]; then
  echo "提示: 你的环境有 HTTP 代理。若 pi 报 UND_ERR_SOCKET，给网关 IP 加精确 NO_PROXY 旁路（undici 不认 CIDR 写法）。"
fi

echo "完成。重开 pi 后可用 /armor status 查看破甲状态 (◕‿◕)"
