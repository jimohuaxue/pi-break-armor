# pi-break-armor 一键安装（Windows PowerShell 5.1+ / pwsh 7）—— 「无限N代」破甲扩展装进 Pi
#
# 用法（任意 Windows 机器）：
#   git clone https://github.com/jimohuaxue/pi-break-armor $env:TEMP\pba
#   & "$env:TEMP\pba\install.ps1"
#
# 可选参数/环境变量：
#   -Gateway URL           顺带把 OpenAI 兼容网关（如 magpie）写进 models.json
#                          （provider id 默认 magpie-catapi，可用 $env:PBA_PROVIDER 覆盖）
#   $env:PBA_API_KEY       -Gateway 模式必需：Authorization: Bearer <key> 的那个 key
#   $env:PBA_DEFAULT_MODEL -Gateway 模式顺带设的默认模型 id（可选）
#   $env:PI_CODING_AGENT_DIR  Pi 的 agent 目录（默认 $env:USERPROFILE\.pi\agent，与 pi 自身同名）
param(
  [string]$Gateway = ""
)
$ErrorActionPreference = "Stop"
$Name = "pi-break-armor"

function Die($m) { Write-Host "错误: $m" -ForegroundColor Red; exit 1 }

# ---- agent 目录 ----
if ($env:PI_CODING_AGENT_DIR) { $PiDir = $env:PI_CODING_AGENT_DIR }
elseif ($env:PI_AGENT_DIR)    { $PiDir = $env:PI_AGENT_DIR }
else                          { $PiDir = Join-Path $env:USERPROFILE ".pi\agent" }

$ExtRoot = Join-Path $PiDir "extensions"
$Dest    = Join-Path $ExtRoot $Name
$Settings = Join-Path $PiDir "settings.json"
$Models   = Join-Path $PiDir "models.json"

# ---- 前置：node（全局，或找 pi 自带的）----
$NodeCmd = Get-Command node -ErrorAction SilentlyContinue
if ($NodeCmd) { $NodeExe = $NodeCmd.Source }
else {
  $cand = Get-ChildItem -Path $PiDir -Recurse -Filter node.exe -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($cand) { $NodeExe = $cand.FullName }
  else { Die "找不到 node：装个 Node >= 22，或先装 pi（它自带 node 后再跑）" }
}
if (-not (Get-Command pi -ErrorAction SilentlyContinue)) {
  Write-Host "提示: 没找到 pi 命令，装完扩展后请自行确认 Pi 已安装" -ForegroundColor Yellow
}

# ---- 取源码：就地运行 或 clone ----
$Src = [string]$PSScriptRoot
$Tmp = $null
$haveLocal = ($Src -ne "") -and (Test-Path (Join-Path $Src "index.ts"))
if (-not $haveLocal) {
  $TmpRoot = $env:TEMP
  if (-not $TmpRoot) { $TmpRoot = [System.IO.Path]::GetTempPath() }
  $Tmp = Join-Path $TmpRoot ("pba-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
  $repoDir = Join-Path $Tmp $Name
  Write-Host "clone https://github.com/jimohuaxue/pi-break-armor ..."
  git clone --depth 1 https://github.com/jimohuaxue/pi-break-armor.git $repoDir 2>$null | Out-Null
  if (-not (Test-Path (Join-Path $repoDir "index.ts"))) {
    if (Get-Command gh -ErrorAction SilentlyContinue) {
      gh repo clone jimohuaxue/pi-break-armor $repoDir | Out-Null
    } else {
      if ($Tmp) { Remove-Item -Recurse -Force $Tmp -ErrorAction SilentlyContinue }
      Die "私有仓库且 git 匿名拉取失败：请装 gh 或配好 SSH key"
    }
  }
  $Src = $repoDir
}

# ---- 拷扩展 ----
New-Item -ItemType Directory -Force -Path $ExtRoot | Out-Null
if (Test-Path $Dest) { Remove-Item -Recurse -Force $Dest }
Copy-Item -Recurse -Force $Src $Dest
$gitDir = Join-Path $Dest ".git"
if (Test-Path $gitDir) { Remove-Item -Recurse -Force $gitDir }
Write-Host "扩展已装到: $Dest"

# ---- 注册进 settings.json（公共 JS，JSON 处理避开 PS5.1 中文转义问题）----
$Helpers = Join-Path $Src "install-helpers.cjs"
& $NodeExe $Helpers register $Settings $Dest
if ($LASTEXITCODE -ne 0) { Die "settings.json 注册失败" }

# ---- 可选：写网关模型 ----
if ($Gateway -ne "") {
  if (-not $env:PBA_API_KEY) { Die "-Gateway 需要 `$env:PBA_API_KEY 提供网关 key" }
  $Provider = "magpie-catapi"
  if ($env:PBA_PROVIDER) { $Provider = $env:PBA_PROVIDER }
  $dm = ""
  if ($env:PBA_DEFAULT_MODEL) { $dm = $env:PBA_DEFAULT_MODEL }
  & $NodeExe $Helpers gateway $Models $Settings $Gateway $env:PBA_API_KEY $Provider $dm
  if ($LASTEXITCODE -ne 0) { Die "网关写入失败" }
}

# ---- 本地代理绕行提醒 ----
if ($env:HTTP_PROXY -or $env:http_proxy) {
  Write-Host "提示: 你的环境有 HTTP 代理。若 pi 报 UND_ERR_SOCKET，给网关 IP 设精确 NO_PROXY 旁路（undici 不认 CIDR 写法）。" -ForegroundColor Yellow
}

Write-Host "完成。重开 pi 后可用 /armor status 查看破甲状态 (◕‿◕)"
if ($Tmp) { Remove-Item -Recurse -Force $Tmp -ErrorAction SilentlyContinue }
