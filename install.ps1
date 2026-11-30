<#
.SYNOPSIS
  xiaohongshu-agent-skill Windows 一键安装脚本（免装 Go）。

.EXAMPLE
  irm https://raw.githubusercontent.com/venciallee/xiaohongshu-agent-skill/main/install.ps1 | iex

.EXAMPLE
  .\install.ps1 -All
  .\install.ps1 -BinOnly
#>
[CmdletBinding()]
param(
  [switch]$Claude,
  [switch]$Codex,
  [switch]$All,
  [switch]$BinOnly,
  [switch]$FromSource,
  [string]$Version = "",
  [string]$BinDir = (Join-Path $env:LOCALAPPDATA "xhs\bin")
)

$ErrorActionPreference = "Stop"
$Repo = if ($env:XHS_REPO) { $env:XHS_REPO } else { "venciallee/xiaohongshu-agent-skill" }

$InstallClaude = $true
$InstallCodex = $false
if ($BinOnly) {
  $InstallClaude = $false
  $InstallCodex = $false
} elseif ($All) {
  $InstallClaude = $true
  $InstallCodex = $true
} elseif ($Codex -and -not $Claude) {
  $InstallClaude = $false
  $InstallCodex = $true
}

$TmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("xhs-install-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $TmpDir -Force | Out-Null

$LocalRepo = ""
if ($PSScriptRoot -and (Test-Path (Join-Path $PSScriptRoot "skills")) -and (Test-Path (Join-Path $PSScriptRoot "tool\go.mod"))) {
  $LocalRepo = $PSScriptRoot
}
$Script:SourceDir = $LocalRepo

function Ensure-SourceDir {
  if ($Script:SourceDir -and (Test-Path (Join-Path $Script:SourceDir "skills"))) { return }
  $ref = if ($Version) { $Version } else { "main" }
  $zipUrl = if ($Version) {
    "https://github.com/$Repo/archive/refs/tags/$Version.zip"
  } else {
    "https://github.com/$Repo/archive/refs/heads/main.zip"
  }
  Write-Host "==> 下载仓库源码包 ($ref)..."
  $zipPath = Join-Path $TmpDir "repo.zip"
  Invoke-WebRequest -Uri $zipUrl -OutFile $zipPath -UseBasicParsing
  $extractDir = Join-Path $TmpDir "repo"
  Expand-Archive -Path $zipPath -DestinationPath $extractDir -Force
  $inner = Get-ChildItem -Path $extractDir -Directory | Select-Object -First 1
  $Script:SourceDir = $inner.FullName
}

function Install-Prebuilt {
  $tag = $Version
  if (-not $tag) {
    try {
      $req = [System.Net.HttpWebRequest]::Create("https://github.com/$Repo/releases/latest")
      $req.AllowAutoRedirect = $false
      $resp = $req.GetResponse()
      $loc = $resp.Headers["Location"]
      $resp.Close()
      if ($loc -and $loc -match "/tag/([^/?#]+)$") {
        $tag = $Matches[1]
      }
    } catch { }
  }
  if (-not $tag) {
    try {
      $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -UseBasicParsing
      $tag = $rel.tag_name
    } catch {
      return $false
    }
  }
  if (-not $tag) { return $false }

  $ver = $tag.TrimStart("v")
  $archive = "xhs_${ver}_windows_amd64.zip"
  $baseUrl = "https://github.com/$Repo/releases/download/$tag"
  $zipPath = Join-Path $TmpDir $archive
  Write-Host "==> 下载预编译 xhs $tag (windows/amd64)..."
  try {
    Invoke-WebRequest -Uri "$baseUrl/$archive" -OutFile $zipPath -UseBasicParsing
  } catch {
    return $false
  }

  $checksumsPath = Join-Path $TmpDir "checksums.txt"
  try {
    Invoke-WebRequest -Uri "$baseUrl/checksums.txt" -OutFile $checksumsPath -UseBasicParsing
    $expected = (Get-Content $checksumsPath | Where-Object { $_ -match "\s+\*?$([regex]::Escape($archive))$" } | Select-Object -First 1)
    if ($expected) {
      $wantHash = ($expected -split "\s+")[0].ToLower()
      $gotHash = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash.ToLower()
      if ($wantHash -ne $gotHash) {
        throw "校验失败：$archive 预期 $wantHash，实际 $gotHash"
      }
    }
  } catch {
    if ($_.Exception.Message -like "校验失败*") { throw }
  }

  $binExtract = Join-Path $TmpDir "bin"
  Expand-Archive -Path $zipPath -DestinationPath $binExtract -Force
  $exe = Join-Path $binExtract "xhs.exe"
  if (-not (Test-Path $exe)) { return $false }
  New-Item -ItemType Directory -Path $BinDir -Force | Out-Null
  Copy-Item -Path $exe -Destination (Join-Path $BinDir "xhs.exe") -Force
  return $true
}

function Install-FromSource {
  if (-not (Get-Command go -ErrorAction SilentlyContinue)) { return $false }
  Ensure-SourceDir
  Write-Host "==> 使用本机 Go 从源码编译 xhs..."
  New-Item -ItemType Directory -Path $BinDir -Force | Out-Null
  Push-Location (Join-Path $Script:SourceDir "tool")
  try {
    & go build -trimpath -o (Join-Path $BinDir "xhs.exe") .
    if ($LASTEXITCODE -ne 0) { return $false }
  } finally {
    Pop-Location
  }
  return $true
}

function Install-SkillsTo([string]$TargetDir) {
  Ensure-SourceDir
  New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
  $dirs = Get-ChildItem -Path (Join-Path $Script:SourceDir "skills") -Directory -Filter "xhs-*"
  foreach ($d in $dirs) {
    $dst = Join-Path $TargetDir $d.Name
    if (Test-Path $dst) { Remove-Item -Path $dst -Recurse -Force }
    Copy-Item -Path $d.FullName -Destination $dst -Recurse -Force
  }
  Write-Host "==> 已安装 $($dirs.Count) 个 skill 到 $TargetDir"
}

try {
  $ok = $false
  if ($FromSource) {
    $ok = Install-FromSource
    if (-not $ok) { throw "未找到 Go 1.22+：https://go.dev/dl/" }
  } else {
    $ok = Install-Prebuilt
    if (-not $ok) {
      Write-Warning "未找到可用的预编译版本，尝试改用本机 Go 源码编译..."
      $ok = Install-FromSource
      if (-not $ok) {
        throw "下载预编译包失败且本机未安装 Go 1.22+。请到 https://github.com/$Repo/releases 查看发布包，或安装 Go 后重试。"
      }
    }
  }

  $xhsExe = Join-Path $BinDir "xhs.exe"
  $verOut = & $xhsExe version
  Write-Host "==> xhs 已安装：$verOut -> $xhsExe"

  if ($InstallClaude) { Install-SkillsTo (Join-Path $HOME ".claude\skills") }
  if ($InstallCodex)  { Install-SkillsTo (Join-Path $HOME ".codex\skills") }

  $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
  if (-not $userPath) { $userPath = "" }
  $parts = $userPath -split ";" | Where-Object { $_ }
  if ($parts -notcontains $BinDir) {
    [Environment]::SetEnvironmentVariable("Path", (($parts + $BinDir) -join ";"), "User")
    $env:Path = "$BinDir;$env:Path"
    Write-Host "==> 已将 $BinDir 加入当前用户的 PATH（新开终端生效）"
  }

  Write-Host ""
  Write-Host "接下来："
  Write-Host "  1. xhs init                  # 在 ~/.xiaohongshu 生成账号配置模板"
  Write-Host "  2. 填好 voice.md 和 sources.md（也可以把 3 篇旧笔记发给 Claude 帮你写）"
  Write-Host "  3. 对 Claude 说「今天写什么」或跑 xhs status"
} finally {
  if (Test-Path $TmpDir) { Remove-Item -Path $TmpDir -Recurse -Force -ErrorAction SilentlyContinue }
}
