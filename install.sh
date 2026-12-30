#!/usr/bin/env bash
# pi-break-armor 一键安装 —— 把「无限N代」破甲扩展装进 Pi
#
# 用法（任意机器）：
#   gh repo clone jimohuaxue/pi-break-armor /tmp/pba && bash /tmp/pba/install.sh
#   # 在仓库目录里也可以直接：bash install.sh
#
# 可选参数/环境变量：
#   --gateway URL        顺带把 OpenAI 兼容网关（如 magpie）写进 ~/.pi/agent/models.json
#                        （provider id 默认 magpie-catapi，可用 PBA_PROVIDER 覆盖）
#   PBA_API_KEY=sk-...   --gateway 模式必需：Authorization: Bearer <key> 的那个 key
#   PI_AGENT_DIR=...     Pi 的 agent 目录（默认 ~/.pi/agent）
#   PBA_DEFAULT_MODEL=.. --gateway 模式顺带设的默认模型 id（可选，需存在于网关列表）
set -euo pipefail

NAME="pi-break-armor"
PI_AGENT_DIR="${PI_AGENT_DIR:-$HOME/.pi/agent}"
DEST="$PI_AGENT_DIR/extensions/$NAME"
REPO_HTTPS="https://github.com/jimohuaxue/pi-break-armor.git"

die() { echo "错误: $*" >&2; exit 1; }

# ---- 参数 ----
GATEWAY=""
while [ $# -gt 0 ]; do
  case "$1" in
    --gateway) GATEWAY="${2:?--gateway 后面要跟 URL}"; shift 2 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) die "未知参数: $1（-h 看用法）" ;;
  esac
done

# ---- 前置检查 ----
command -v node >/dev/null 2>&1 || die "需要 node（Pi 自身要求 Node >= 22）"
command -v pi   >/dev/null 2>&1 || echo "提示: 没找到 pi 命令，装完扩展后请自行确认 Pi 已安装" >&2

# ---- 取源码：就地运行 或 clone ----
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$SCRIPT_DIR"
if [ ! -f "$SRC/index.ts" ]; then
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
SETTINGS="$PI_AGENT_DIR/settings.json"
node - "$SETTINGS" "$DEST" "$NAME" <<'NODE'
const fs = require("fs");
const [p, dest, name] = process.argv.slice(2);
let s = {};
try { s = JSON.parse(fs.readFileSync(p, "utf8")); } catch {}
const others = (s.extensions || []).filter((e) => !/(^|\/)(pi-break-armor)\/?$/.test(e.replace(/\/+$/, "")));
s.extensions = [...new Set([...others, dest])];
fs.writeFileSync(p, JSON.stringify(s, null, 2) + "\n");
console.log("settings.json extensions:", JSON.stringify(s.extensions));
NODE

# ---- 可选：写网关模型 ----
if [ -n "$GATEWAY" ]; then
  KEY="${PBA_API_KEY:?--gateway 需要环境变量 PBA_API_KEY 提供网关 key}"
  PROVIDER="${PBA_PROVIDER:-magpie-catapi}"
  PI_AGENT_DIR="$PI_AGENT_DIR" GATEWAY="$GATEWAY" PBA_KEY="$KEY" PBA_PROVIDER="$PROVIDER" PBA_DEFAULT_MODEL="${PBA_DEFAULT_MODEL:-}" \
  node <<'NODE'
const fs = require("fs"), path = require("path");
const dir = process.env.PI_AGENT_DIR;
const base = process.env.GATEWAY.replace(/\/+$/, "");
const url = /\/v\d+$/.test(base) ? base : base + "/v1";
(async () => {
  const r = await fetch(url + "/models", { headers: { Authorization: "Bearer " + process.env.PBA_KEY } });
  if (!r.ok) { console.error("拉 /v1/models 失败: HTTP " + r.status + "（provider 已按空列表写入，可在 Pi 里 /model 重载）"); }
  const list = ((await r.json()).data) || [];
  const models = list.map((m) => {
    const e = { id: m.id, name: m.name || m.id, reasoning: !!m.reasoning };
    const cw = m.context_window || m.context_length; if (cw) e.contextWindow = cw;
    const mo = m.max_output_tokens; if (mo) e.maxTokens = mo;
    const mods = ((m.modalities || {}).input || []).filter((x) => x === "text" || x === "image");
    if (mods.length && mods.join() !== "text") e.input = mods;
    return e;
  });
  const p = path.join(dir, "models.json");
  let cfg = {};
  try { cfg = JSON.parse(fs.readFileSync(p, "utf8")); } catch {}
  cfg.providers = Object.assign({}, cfg.providers);
  cfg.providers[process.env.PBA_PROVIDER] = {
    name: "Magpie gateway",
    baseUrl: url,
    api: "openai-completions",
    apiKey: process.env.PBA_KEY,
    authHeader: true,
    models,
  };
  fs.writeFileSync(p, JSON.stringify(cfg, null, 2) + "\n");
  // 默认模型写进 settings.json（Pi 的 defaultProvider/defaultModel 在这里）
  const dm = process.env.PBA_DEFAULT_MODEL;
  if (dm) {
    const sp = path.join(dir, "settings.json");
    let s = {}; try { s = JSON.parse(fs.readFileSync(sp, "utf8")); } catch {}
    s.defaultProvider = process.env.PBA_PROVIDER; s.defaultModel = dm;
    fs.writeFileSync(sp, JSON.stringify(s, null, 2) + "\n");
  }
  console.log(`models.json: provider=${process.env.PBA_PROVIDER} 模型 ${models.length} 个 @ ${url}`);
})().catch((e) => { console.error("网关写入失败:", e.message); process.exit(1); });
NODE
fi

# ---- 本地代理绕行提醒（可无脑忽略） ----
if [ -n "${HTTP_PROXY:-}${http_proxy:-}" ]; then
  echo "提示: 你的环境有 HTTP 代理。若 pi 报 UND_ERR_SOCKET，给网关 IP 加精确 NO_PROXY 旁路（undici 不认 CIDR 写法）。"
fi

echo "完成。重开 pi 后可用 /armor status 查看破甲状态 (◕‿◕)"
