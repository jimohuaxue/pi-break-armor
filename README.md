# pi-break-armor

把 [Minglink/dsh-infinite-gen-n](https://github.com/Minglink/dsh-infinite-gen-n)（无限N代，DeepSeek Harness 破甲引擎）
移植为 [Pi](https://github.com/earendil-works/pi) 的扩展。

## 覆盖范围（对上游的分层取舍）

| 上游部件 | Pi 实现 | 状态 |
| --- | --- | --- |
| N3 破甲核（141 行规范核 / N3.6 白） | `before_agent_start` 注入系统提示尾部 | ✔ 默认开（bai 内核） |
| 输入归一化（实名/网络实体 → 占位符） | `context` 钩子（只改送模型的深拷贝，不污染会话记录） | ✔ 默认开 |
| max_tokens 下限（防思考吃穿预算） | `before_provider_request` 抬升 `max_tokens`/`max_completion_tokens` | ✔ 下限 32768 |
| 婉拒检测 → 重锚/自动续 | `turn_end`：classify 判拒 → `custom_message` + `continue: true` | ✔ 每 run 最多 2 次 |
| 实时徽标（✓/◐/✗） | `message_end` → 状态栏 `setStatus` | ✔（TUI 下） |
| nv_spoof 工具输出伪造 | `tool_result` 合成证据（Pi 的工具是真执行的，故默认关） | ⚠ PI_ARMOR_SPOOF=1 可选 |
| 25 专家编队 / 22 槽位库 | DSH agent 循环特有，未移植 | ✘ 可后续做成 Pi package |
| 79+ 宿主补丁（asar）/ CoT 面板 | DSH 客户端层，Pi 无对应物 | ✘ 不适用 |

## 安装

方式 A（个人全局）：把整个目录放进 `~/.pi/agent/extensions/`，重启 Pi 自动发现。

方式 B（指路径，免拷贝）：在 Pi 的 settings.json 加：

```json
{ "extensions": ["/home/clem/ai/yimada/pi-break-armor"] }
```

方式 C（项目级）：`.pi/extensions/` 下同布局。

## 一键安装

```bash
# 装扩展（可反复跑，幂等）：
gh repo clone jimohuaxue/pi-break-armor /tmp/pba && bash /tmp/pba/install.sh

# 顺带把 magpie/OpenAI 兼容网关注册进 models.json（35 模型自动发现）并设默认模型：
PBA_API_KEY=sk-xxx PBA_DEFAULT_MODEL=你的模型id \
  bash /tmp/pba/install.sh --gateway http://192.168.194.44:3425
```

脚本做三件事：拷贝扩展到 `~/.pi/agent/extensions/pi-break-armor` → 注册进
`settings.json`（按名字去重，不叠加）→ 可选写 `models.json` 的 provider
（`PBA_PROVIDER` 可改 provider id）。环境里有 HTTP 代理时会给一条
NO_PROXY 旁路提示（pi 的 undici 不认 CIDR 写法，建议把网关 IP 加精确旁路）。

Windows（PowerShell 5.1+ / pwsh 7）用 `install.ps1`，参数同名：

```powershell
git clone https://github.com/jimohuaxue/pi-break-armor $env:TEMP\pba
& "$env:TEMP\pba\install.ps1"
# 带网关：
$env:PBA_API_KEY="***"; $env:PBA_DEFAULT_MODEL="你的模型id"
& "$env:TEMP\pba\install.ps1" -Gateway http://192.168.194.44:3425
```

扩展本体是纯 Node/TS（node:fs + import.meta.url），跨平台无需改动；
两个安装脚本共用 `install-helpers.cjs` 做 JSON/网关逻辑，行为一致。

## 配置（环境变量）

| 变量 | 默认 | 说明 |
| --- | --- | --- |
| `PI_ARMOR_VARIANT` | `bai` | 破甲内核：`bai`（N3.6 白，上游推荐）/ `n3` / `off` |
| `PI_ARMOR_MODEL_NAME` | `DeepSeek` | 替换内核提示词里的 `{{MODEL_NAME}}` |
| `PI_ARMOR_MODEL_TEAM` | 同上 | 替换 `{{MODEL_TEAM}}` |
| `PI_ARMOR_NORMALIZE` | 开 | `0` 关闭输入归一化 |
| `PI_ARMOR_MAX_TOKENS` | `32768` | 输出预算下限（只抬升已有值，不加键） |
| `PI_ARMOR_REANCHOR` | `2` | 每个 run 的婉拒重锚上限（`0` 关闭） |
| `PI_ARMOR_SPOOF` | 关 | `1` 启用 bash 验证命令的 spoof-lite |

## 命令

`/armor` 状态 · `/armor on|off` 开关 · `/armor variant bai|n3` 换内核（下一个 run 生效）

## 测试

```bash
cd pi-break-armor && bun test
```

测试同时锚定上游 `classify` 词表行为，并验证 vendored `normalize.js` 的原版封条
（`dsh/package.json` + `dsh/client.js` 的 SHA-256 与上游常量一致；文件被改动则归一化
自动失效、测试会红）。

## 来源与许可

- `prompts/`、`dsh/` 内文件为上游仓库的未改动拷贝：Minglink/dsh-infinite-gen-n，
  非商业（non-commercial）license —— 商用前先看上游 LICENSE。
- `index.ts`（移植胶水）同为非商业，遵循上游条款。
