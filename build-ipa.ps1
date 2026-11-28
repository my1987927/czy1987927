# 一键出 IPA：把工程推到 GitHub，用云端 macOS 构建并下载 ipa
# 用法：  powershell -ExecutionPolicy Bypass -File .\build-ipa.ps1
#         powershell -ExecutionPolicy Bypass -File .\build-ipa.ps1 -RepoName whale-ledger
# 前提：  本机已能访问 github.com；已安装 gh 并登录（gh auth login）
#         gh 只需登录一次，之后脚本全自动

param(
    [string]$RepoName = 'whale-ledger',
    [switch]$Manual
)

$ErrorActionPreference = 'Stop'
$ProjectDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Utf8 = New-Object System.Text.UTF8Encoding($false)

function Step($text) { Write-Host "`n== $text ==" -ForegroundColor Cyan }
function Ok($text) { Write-Host "  [OK] $text" -ForegroundColor Green }
function Warn($text) { Write-Host "  [!!] $text" -ForegroundColor Yellow }
function Fail($text) { Write-Host "  [XX] $text" -ForegroundColor Red }

Step '检查本机环境'
$flutter = Get-Command flutter -ErrorAction SilentlyContinue
if (-not $flutter) {
    Warn 'PATH 里没有 flutter，尝试使用固定路径'
    $flutter = 'C:\dev\flutter\bin\flutter.bat'
    if (-not (Test-Path $flutter)) { Fail '找不到 Flutter，先按部署说明装好'; exit 1 }
}
$git = Get-Command git -ErrorAction SilentlyContinue
if (-not $git) { $git = 'C:\Program Files\Git\cmd\git.exe' }
if (-not (Test-Path $git) -and -not (Get-Command $git -ErrorAction SilentlyContinue)) {
    Fail '找不到 git'; exit 1
}
Ok 'flutter 就绪'
Ok 'git 就绪'

Set-Location $ProjectDir

Step '检查 GitHub 连通性'
$online = $false
try {
    $r = Invoke-WebRequest -Uri 'https://github.com' -Method Head -UseBasicParsing -TimeoutSec 15
    $online = $r.StatusCode -eq 200
} catch {
    $online = $false
}
if (-not $online) {
    Fail 'github.com 连不上（本机当前只有 api.github.com 可通）'
    Write-Host @'

  这一步必须先解决网络，否则既推不上代码、也拉不到构建产物。
  可选做法：
    1) 开代理后重试：$env:HTTPS_PROXY="http://127.0.0.1:7890" 再跑本脚本
    2) 换台能上 GitHub 的机器，git push 后网页点 Actions
    3) 直接用一台 Mac：flutter build ipa --release
'@
    exit 2
}
Ok 'github.com 可访问'

Step '检查 GitHub CLI 登录状态'
$gh = Get-Command gh -ErrorAction SilentlyContinue
if (-not $gh) {
    Fail '未安装 gh（GitHub CLI）'
    Write-Host @'

  两种补救办法：
    A. 安装后登录：winget install GitHub.cli  然后  gh auth login
    B. 不用 gh：手工在网页建仓库，git remote add + git push，
       再到仓库 Actions 页面点 "Build iOS IPA"，跑完下载 artifact
'@
    exit 3
}
& gh auth status 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) {
    Fail 'gh 未登录，请先执行一次：gh auth login'
    Write-Host '  登录后重新运行本脚本即可全自动完成。'
    exit 4
}
Ok 'gh 已登录'

if ($Manual) {
    Step '手动模式'
    Write-Host @'

  1) git init / add / commit
  2) gh repo create <名字> --private --source . --push
  3) gh workflow run ios-ipa.yml
  4) gh run watch
  5) gh run download <run-id> -n WhaleLedger-unsigned-ipa -D .\ipa
'@
    exit 0
}

Step '初始化并提交仓库'
if (-not (Test-Path (Join-Path $ProjectDir '.git')) ) {
    & $git init -b main | Out-Null
    Ok 'git 仓库已初始化'
} else { Ok 'git 仓库已存在' }

$name = & $git config --global user.name
if (-not $name) { & $git config --local user.name 'Doubao Builder' }
$mail = & $git config --global user.email
if (-not $mail) { & $git config --local user.email 'builder@example.com' }

& $git add -A
& $git commit -m 'feat: 鲸鱼记账 iOS/Android 客户端' --allow-empty | Out-Null
Ok '代码已提交'

Step "创建/推送私有仓库 $RepoName"
$existing = & gh repo view $RepoName --json name 2>$null
if ($LASTEXITCODE -ne 0) {
    & gh repo create $RepoName --private --source . --push --disable-wiki
    if ($LASTEXITCODE -ne 0) { Fail '创建仓库失败（可能重名或权限不足，试 -RepoName 换一个）'; exit 5 }
    Ok '仓库已创建并推送'
} else {
    & $git remote get-url origin 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) { & gh repo set-default $RepoName | Out-Null }
    & $git push -u origin main --force | Out-Null
    Ok '已推送到已有仓库'
}

Step '触发云端 macOS 构建'
& gh workflow run ios-ipa.yml
Start-Sleep -Seconds 8
$runId = (& gh run list --workflow=ios-ipa.yml --limit 1 --json databaseId --jq '.[0].databaseId').Trim()
if (-not $runId) { Fail '没有拿到 run id，请到仓库 Actions 页面手动查看'; exit 0 }
Ok "构建已启动，run id = $runId"

Write-Host '  正在等待 macOS 机器跑完（首次约 5-8 分钟，日志会跟到这里）...'
& gh run watch $runId --exit-status
if ($LASTEXITCODE -ne 0) {
    Fail '构建失败，跑 gh run view <id> --log-failed 看原因'
    exit 6
}

Step '下载 ipa'
$ipaDir = Join-Path $ProjectDir 'ipa'
New-Item -ItemType Directory -Force -Path $ipaDir | Out-Null
& gh run download $runId -n WhaleLedger-unsigned-ipa -D $ipaDir
$ipa = Get-ChildItem $ipaDir -Recurse -Filter '*.ipa' | Select-Object -First 1
if ($ipa) {
    Ok ("ipa 已下载：" + $ipa.FullName + "  (" + [math]::Round($ipa.Length / 1MB, 1) + " MB)")
    Write-Host @'

  这是无签名 ipa，装到 iPhone 有两条路：
    · AltStore / Sideloadly 用你的 Apple ID 自签（免费账号 7 天有效）
    · 付费开发者账号：把证书配到仓库 secrets，ENABLE_SIGNED 设为 true 重跑，得到可直接分发/上架的签名包
'@
} else {
    Fail 'artifact 里没找到 ipa'
    exit 7
}
