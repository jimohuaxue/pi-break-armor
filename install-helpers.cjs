// pi-break-armor 安装脚本的公共实现（Node >= 18，install.sh 与 install.ps1 共用）
// 用法: node install-helpers.js register <settings.json> <扩展目标目录>
//       node install-helpers.js gateway <models.json> <settings.json> <baseUrl> <key> <provider> [defaultModel]
const fs = require("fs");

function readJson(p) { try { return JSON.parse(fs.readFileSync(p, "utf8")); } catch { return {}; } }
function writeJson(p, o) { fs.writeFileSync(p, JSON.stringify(o, null, 2) + "\n"); }

// 按 basename 认自家扩展（兼容 / 与 \ 两种分隔），重复安装不叠加
const isOurs = (e) => /(^|[\/\\])pi-break-armor[\/\\]*$/.test(String(e).replace(/[\/\\]+$/, ""));

function register(settings, dest) {
  const s = readJson(settings);
  const others = (s.extensions || []).filter((e) => !isOurs(e));
  s.extensions = [...new Set([...others, dest])];
  writeJson(settings, s);
  console.log("settings.json extensions:", JSON.stringify(s.extensions));
}

async function gateway(modelsPath, settingsPath, base, key, provider, defaultModel) {
  const trimmed = String(base).replace(/[\/]+$/, "");
  const full = /\/v\d+$/.test(trimmed) ? trimmed : trimmed + "/v1";
  let list = [];
  const r = await fetch(full + "/models", { headers: { Authorization: "Bearer " + key } });
  if (!r.ok) console.error("拉 /v1/models 失败: HTTP " + r.status + "（provider 按空列表写入，可在 Pi 里 /model 重载）");
  else list = ((await r.json()).data) || [];
  const models = list.map((m) => {
    const e = { id: m.id, name: m.name || m.id, reasoning: !!m.reasoning };
    const cw = m.context_window || m.context_length; if (cw) e.contextWindow = cw;
    const mo = m.max_output_tokens; if (mo) e.maxTokens = mo;
    const mods = ((m.modalities || {}).input || []).filter((x) => x === "text" || x === "image");
    if (mods.length && mods.join() !== "text") e.input = mods;
    return e;
  });
  const cfg = readJson(modelsPath);
  cfg.providers = Object.assign({}, cfg.providers);
  cfg.providers[provider] = {
    name: "Magpie gateway",
    baseUrl: full,
    api: "openai-completions",
    apiKey: key,
    authHeader: true,
    models,
  };
  writeJson(modelsPath, cfg);
  console.log("models.json: provider=" + provider + " 模型 " + models.length + " 个 @ " + full);
  if (defaultModel) {
    const s = readJson(settingsPath);
    s.defaultProvider = provider;
    s.defaultModel = defaultModel;
    writeJson(settingsPath, s);
    console.log("默认模型: " + provider + "/" + defaultModel);
  }
}

const [cmd, ...args] = process.argv.slice(2);
if (cmd === "register") register.apply(null, args);
else if (cmd === "gateway") gateway.apply(null, args).catch((e) => { console.error("网关写入失败:", e.message); process.exit(1); });
else { console.error("用法: install-helpers.js <register|gateway> ..."); process.exit(2); }
