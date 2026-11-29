<#
.SYNOPSIS
  Install / uninstall the Niangao desktop pet (年糕桌宠) on Windows x64.

.DESCRIPTION
  Downloads the latest portable build from GitHub Releases, verifies SHA-256,
  extracts it to a per-user folder, creates shortcuts, and launches it.
  Idempotent: running it again upgrades the existing install in place.

  Agent usage (one line):
    powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/xjsbx8/niangao-pet/main/install.ps1 | iex"

  Human usage:
    .\install.ps1                 # install or upgrade, then launch
    .\install.ps1 -NoLaunch       # install only
    .\install.ps1 -Json           # machine-readable result
    .\install.ps1 -Uninstall      # remove app, shortcuts (keeps nothing behind)

.PARAMETER Version
  Release tag to install, e.g. v1.0.0. Default: latest.

.PARAMETER Dir
  Install directory. Default: %LOCALAPPDATA%\Programs\NiangaoPet

.PARAMETER NoLaunch
  Do not start the app after installing.

.PARAMETER Uninstall
  Remove the app and its shortcuts.

.PARAMETER Json
  Print a single JSON object as the last line (for agents / automation).

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/xjsbx8/niangao-pet/main/install.ps1 | iex"

.NOTES
  Windows 10/11 x64 only. The build is unsigned, so SmartScreen may warn on first run.
#>
[CmdletBinding()]
param(
  [string]$Version = 'latest',
  [string]$Dir,
  [switch]$NoLaunch,
  [switch]$Uninstall,
  [switch]$Json
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

$Repo = 'xjsbx8/niangao-pet'
$AppName = '年糕桌宠'
$StartedAt = Get-Date

if (-not $Dir -or $Dir.Trim() -eq '') {
  $Dir = Join-Path $env:LOCALAPPDATA 'Programs\NiangaoPet'
}
$Dir = [System.IO.Path]::GetFullPath($Dir)
$Exe = Join-Path $Dir ($AppName + '.exe')
$Desktop = [Environment]::GetFolderPath('Desktop')
$StartMenu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
$LnkDesktop = Join-Path $Desktop ($AppName + '.lnk')
$LnkStart = Join-Path $StartMenu ($AppName + '.lnk')

function Write-Step([string]$Text) {
  if (-not $Json) { Write-Host ("[niangao] " + $Text) }
}

function Get-ProcessSafe([string]$Name) {
  try { return @(Get-Process -Name $Name -ErrorAction SilentlyContinue) } catch { return @() }
}

function Stop-App {
  $procs = Get-ProcessSafe $AppName
  foreach ($p in $procs) {
    try { $p.CloseMainWindow() | Out-Null } catch { }
  }
  Start-Sleep -Milliseconds 800
  foreach ($p in (Get-ProcessSafe $AppName)) {
    try { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } catch { }
  }
  Start-Sleep -Milliseconds 400
  return $procs.Count
}

function Remove-Shortcuts {
  foreach ($path in @($LnkDesktop, $LnkStart)) {
    if ($path -and (Test-Path -LiteralPath $path)) {
      Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    }
  }
}

function New-Shortcuts {
  $shell = New-Object -ComObject WScript.Shell
  foreach ($path in @($LnkDesktop, $LnkStart)) {
    try {
      $lnk = $shell.CreateShortcut($path)
      $lnk.TargetPath = $Exe
      $lnk.WorkingDirectory = $Dir
      $lnk.IconLocation = ($Exe + ',0')
      $lnk.Description = '年糕桌宠 - 桌面悬浮章鱼'
      $lnk.Save()
    } catch { }
  }
}

function Invoke-Download([string]$Url, [string]$OutFile) {
  $lastError = $null
  for ($i = 1; $i -le 3; $i++) {
    try {
      Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing -TimeoutSec 1800
      if ((Test-Path -LiteralPath $OutFile) -and (Get-Item -LiteralPath $OutFile).Length -gt 1048576) { return }
      throw 'downloaded file looks too small'
    } catch {
      $lastError = $_.Exception.Message
      if (Test-Path -LiteralPath $OutFile) { Remove-Item -LiteralPath $OutFile -Force -ErrorAction SilentlyContinue }
      # fallback to curl.exe (handles more proxies / TLS quirks)
      if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
        try {
          & curl.exe -sSL --ssl-no-revoke --retry 3 --retry-delay 2 -o $OutFile $Url
          if ((Test-Path -LiteralPath $OutFile) -and (Get-Item -LiteralPath $OutFile).Length -gt 1048576) { return }
        } catch { }
      }
      Start-Sleep -Seconds (2 * $i)
    }
  }
  throw ("下载失败：" + $lastError)
}

function Expand-Zip([string]$Zip, [string]$Destination) {
  if (Test-Path -LiteralPath $Destination) { Remove-Item -LiteralPath $Destination -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $Destination | Out-Null
  $tar = Get-Command tar.exe -ErrorAction SilentlyContinue
  if ($tar) {
    & $tar.Source -xf $Zip -C $Destination
    if ($LASTEXITCODE -eq 0 -and (Get-ChildItem -LiteralPath $Destination -Force | Measure-Object).Count -gt 0) { return }
  }
  Expand-Archive -LiteralPath $Zip -DestinationPath $Destination -Force
}

function Finish([bool]$Ok, [string]$Action, $Extra) {
  $result = [ordered]@{
    ok        = $Ok
    action    = $Action
    app       = 'niangao-pet'
    repo      = ('https://github.com/' + $Repo)
    dir       = $Dir
    exe       = $Exe
    version   = $Version
    launched  = $false
    shortcuts = @{ desktop = $LnkDesktop; startMenu = $LnkStart }
    seconds   = [Math]::Round(((Get-Date) - $StartedAt).TotalSeconds, 1)
  }
  if ($Extra) {
    foreach ($k in $Extra.Keys) { $result[$k] = $Extra[$k] }
  }
  if ($Json) {
    Write-Output ($result | ConvertTo-Json -Compress -Depth 5)
  } else {
    if ($Ok) {
      Write-Host ''
      Write-Host ("[niangao] 完成：" + $Action + "  " + $Dir)
      if ($result['launched']) { Write-Host '[niangao] 桌宠已启动，看屏幕右下角。' }
      Write-Host '[niangao] 卸载：install.ps1 -Uninstall'
    } else {
      Write-Host ''
      Write-Host ("[niangao] 失败：" + $result['error'])
    }
  }
}

# ---------------------------------------------------------------- uninstall
if ($Uninstall) {
  Write-Step '正在卸载…'
  $killed = Stop-App
  Remove-Shortcuts
  $removed = $false
  if (Test-Path -LiteralPath $Dir) {
    try {
      Remove-Item -LiteralPath $Dir -Recurse -Force
      $removed = $true
    } catch {
      Finish $false 'uninstall' @{ error = ('删除目录失败，请先关闭桌宠后重试：' + $_.Exception.Message); stillPresent = (Test-Path -LiteralPath $Dir) }
      exit 1
    }
  }
  $stillThere = (Test-Path -LiteralPath $Exe) -or (Test-Path -LiteralPath $LnkDesktop) -or (Test-Path -LiteralPath $LnkStart)
  if ($stillThere) {
    Finish $false 'uninstall' @{ error = '仍有残留文件或快捷方式'; stillPresent = $true }
    exit 1
  }
  Finish $true 'uninstall' @{ removed = $removed; stoppedProcesses = $killed; files = 0 }
  exit 0
}

# ---------------------------------------------------------------- resolve release
$headers = @{ 'User-Agent' = 'niangao-pet-installer'; 'Accept' = 'application/vnd.github+json' }
$release = $null
try {
  $releaseUrl = if ($Version -eq 'latest') { "https://api.github.com/repos/$Repo/releases/latest" } else { "https://api.github.com/repos/$Repo/releases/tags/$Version" }
  $release = Invoke-RestMethod -Uri $releaseUrl -Headers $headers -TimeoutSec 60
} catch {
  Write-Step ('GitHub API 不可用，改用直链回退：' + $_.Exception.Message)
}

$assetName = $null
$assetUrl = $null
$expectSha = $null

if ($release) {
  $asset = @($release.assets | Where-Object { $_.name -like 'niangao-pet-win32-x64-*.zip' })[0]
  if (-not $asset) { Finish $false 'install' @{ error = '该版本没有 Windows x64 压缩包' }; exit 1 }
  $assetName = $asset.name
  $assetUrl = $asset.browser_download_url
  $Version = $release.tag_name
  Write-Step ('目标版本 ' + $Version + '，资源 ' + $assetName)
  $sumsAsset = @($release.assets | Where-Object { $_.name -eq 'SHA256SUMS.txt' })[0]
  if ($sumsAsset) {
    try {
      $sumsText = (Invoke-WebRequest -Uri $sumsAsset.browser_download_url -UseBasicParsing -TimeoutSec 60).Content
      foreach ($line in ($sumsText -split "`n")) {
        if ($line -match '([0-9a-fA-F]{64})\s+\*?(.+)$') {
          if ($matches[2].Trim() -eq $assetName) { $expectSha = $matches[1].ToLower() }
        }
      }
    } catch { }
  }
} else {
  Write-Step '按 latest 直链解析安装包…'
  $sumsUrl = "https://github.com/$Repo/releases/latest/download/SHA256SUMS.txt"
  try {
    $sumsText = (Invoke-WebRequest -Uri $sumsUrl -UseBasicParsing -TimeoutSec 60).Content
    foreach ($line in ($sumsText -split "`n")) {
      if ($line -match '([0-9a-fA-F]{64})\s+\*?(.+)$') {
        if ($matches[2].Trim() -like 'niangao-pet-win32-x64-*.zip') {
          $assetName = $matches[2].Trim()
          $expectSha = $matches[1].ToLower()
        }
      }
    }
  } catch { }
  if (-not $assetName) { Finish $false 'install' @{ error = '无法解析下载地址，请检查网络或手动从 Releases 下载' }; exit 1 }
  $assetUrl = "https://github.com/$Repo/releases/latest/download/$assetName"
  $Version = 'latest'
}

# ---------------------------------------------------------------- download
$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('niangao-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $tempRoot | Out-Null
$zipPath = Join-Path $tempRoot $assetName
$stage = Join-Path $tempRoot 'app'

try {
  Write-Step '正在下载（约 140 MB）…'
  Invoke-Download $assetUrl $zipPath
  $sizeMb = [Math]::Round((Get-Item -LiteralPath $zipPath).Length / 1MB, 1)
  Write-Step ('下载完成 ' + $sizeMb + ' MB，校验 SHA-256…')

  $actualSha = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLower()
  if ($expectSha -and $actualSha -ne $expectSha) {
    Finish $false 'install' @{ error = 'SHA-256 不匹配，已中止'; expected = $expectSha; actual = $actualSha }
    exit 1
  }
  if (-not $expectSha) { Write-Step '未取得官方校验值，仅计算哈希' }

  Write-Step '解压…'
  Expand-Zip $zipPath $stage
  if (-not (Test-Path -LiteralPath (Join-Path $stage ($AppName + '.exe')))) {
    Finish $false 'install' @{ error = '压缩包内未找到主程序' }
    exit 1
  }

  Write-Step '安装到 ' + $Dir
  $null = Stop-App
  if (Test-Path -LiteralPath $Dir) { Remove-Item -LiteralPath $Dir -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $Dir | Out-Null
  Get-ChildItem -LiteralPath $stage -Force | Move-Item -Destination $Dir -Force
  # 去掉从网络继承的“来自其他计算机”标记，避免首次启动被 SmartScreen 拦下
  Get-ChildItem -LiteralPath $Dir -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue
  New-Shortcuts

  $files = (Get-ChildItem -LiteralPath $Dir -Recurse -File | Measure-Object).Count
  $launched = $false
  if (-not $NoLaunch) {
    Write-Step '启动桌宠…'
    Start-Process -FilePath $Exe -WorkingDirectory $Dir
    for ($i = 0; $i -lt 30; $i++) {
      Start-Sleep -Milliseconds 500
      $p = @(Get-Process -Name $AppName -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 })
      if ($p.Count -gt 0) { $launched = $true; break }
    }
  }

  Finish $true 'install' ([ordered]@{
      files    = $files
      sha256   = $actualSha
      launched = $launched
      asset    = $assetName
    })
  exit 0
} catch {
  Finish $false 'install' @{ error = $_.Exception.Message }
  exit 1
} finally {
  if (Test-Path -LiteralPath $tempRoot) { Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue }
}
