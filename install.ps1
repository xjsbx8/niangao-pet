<#
.SYNOPSIS
  Install / uninstall the Niangao desktop pet on Windows x64.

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
    .\install.ps1 -Uninstall      # remove app and shortcuts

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

.PARAMETER ZipPath
  Install from a local zip instead of downloading (offline / mirror install).

.NOTES
  Windows 10/11 x64 only. App name is read from the package itself, so this
  script stays ASCII-only and works under Windows PowerShell 5.1.
#>
[CmdletBinding()]
param(
  [string]$Version = 'latest',
  [string]$Dir,
  [switch]$NoLaunch,
  [switch]$Uninstall,
  [string]$ZipPath,
  [switch]$Json
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$Repo = 'xjsbx8/niangao-pet'
$StartedAt = Get-Date

if (-not $Dir -or $Dir.Trim() -eq '') {
  $Dir = Join-Path $env:LOCALAPPDATA 'Programs\NiangaoPet'
}
$Dir = [System.IO.Path]::GetFullPath($Dir)
$Desktop = [Environment]::GetFolderPath('Desktop')
$StartMenu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
$AppExeName = $null   # discovered from the package
$Exe = $null
$LnkDesktop = $null
$LnkStart = $null

function Write-Step([string]$Text) {
  if (-not $Json) { Write-Host ('[niangao] ' + $Text) }
}

function Find-AppExe([string]$Root) {
  if (-not (Test-Path -LiteralPath $Root)) { return $null }
  $candidates = @(Get-ChildItem -LiteralPath $Root -Filter '*.exe' -File -ErrorAction SilentlyContinue)
  if ($candidates.Count -eq 0) { return $null }
  return ($candidates | Sort-Object Length -Descending | Select-Object -First 1)
}

function Get-ProcessSafe([string]$Name) {
  if (-not $Name) { return @() }
  try { return @(Get-Process -Name $Name -ErrorAction SilentlyContinue) } catch { return @() }
}

function Stop-App([string]$Name) {
  $procs = Get-ProcessSafe $Name
  foreach ($p in $procs) { try { $p.CloseMainWindow() | Out-Null } catch { } }
  Start-Sleep -Milliseconds 900
  foreach ($p in (Get-ProcessSafe $Name)) { try { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } catch { } }
  Start-Sleep -Milliseconds 400
  return $procs.Count
}

function New-Shortcuts {
  $shell = New-Object -ComObject WScript.Shell
  foreach ($path in @($LnkDesktop, $LnkStart)) {
    if (-not $path) { continue }
    try {
      $lnk = $shell.CreateShortcut($path)
      $lnk.TargetPath = $Exe
      $lnk.WorkingDirectory = $Dir
      $lnk.IconLocation = ($Exe + ',0')
      $lnk.Description = 'Niangao desktop pet'
      $lnk.Save()
    } catch { }
  }
}

function Remove-Shortcuts {
  foreach ($path in @($LnkDesktop, $LnkStart)) {
    if ($path -and (Test-Path -LiteralPath $path)) {
      Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    }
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
      if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
        try {
          & curl.exe -sSL --ssl-no-revoke --retry 3 --retry-delay 2 -o $OutFile $Url
          if ((Test-Path -LiteralPath $OutFile) -and (Get-Item -LiteralPath $OutFile).Length -gt 1048576) { return }
        } catch { }
      }
      Start-Sleep -Seconds (2 * $i)
    }
  }
  throw ('Download failed: ' + $lastError)
}

function Get-Text([string]$Url) {
  $text = $null
  try {
    $resp = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 60
    $content = $resp.Content
    if ($content -is [byte[]]) { $text = [System.Text.Encoding]::UTF8.GetString($content) } else { $text = [string]$content }
    if ($text) { return $text }
  } catch { }
  # curl fallback: some Windows TLS stacks fail the revocation check on release-assets CDN
  try {
    $tmp = [System.IO.Path]::GetTempFileName()
    & curl.exe -sSL --ssl-no-revoke --retry 2 -o $tmp $Url
    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $tmp)) {
      $text = Get-Content -LiteralPath $tmp -Raw -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    if ($text) { return $text }
  } catch { }
  return $null
}

function Expand-Zip([string]$Zip, [string]$Destination) {
  if (Test-Path -LiteralPath $Destination) { Remove-Item -LiteralPath $Destination -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $Destination | Out-Null
  $tar = Get-Command tar.exe -ErrorAction SilentlyContinue
  if ($tar) {
    & $tar.Source -xf $Zip -C $Destination
    if ($LASTEXITCODE -eq 0 -and (Get-ChildItem -LiteralPath $Destination -Force | Measure-Object).Count -gt 0) { return }
    Get-ChildItem -LiteralPath $Destination -Force | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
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
    exeName   = $AppExeName
    version   = $Version
    launched  = $false
    shortcuts = @{ desktop = $LnkDesktop; startMenu = $LnkStart }
    seconds   = [Math]::Round(((Get-Date) - $StartedAt).TotalSeconds, 1)
  }
  if ($Extra) { foreach ($k in $Extra.Keys) { $result[$k] = $Extra[$k] } }
  if ($Json) {
    # Escape non-ASCII to \uXXXX so the JSON survives any console code page.
    $jsonText = $result | ConvertTo-Json -Compress -Depth 5
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $jsonText.ToCharArray()) {
      $code = [int]$ch
      if ($code -gt 127) { [void]$sb.Append(('\u{0:x4}' -f $code)) } else { [void]$sb.Append($ch) }
    }
    Write-Output $sb.ToString()
  } elseif ($Ok) {
    Write-Host ''
    Write-Host ('[niangao] OK: ' + $Action + ' -> ' + $Dir)
    if ($result['launched']) { Write-Host '[niangao] The pet is running now.' }
    Write-Host '[niangao] Uninstall: install.ps1 -Uninstall'
  } else {
    Write-Host ''
    Write-Host ('[niangao] FAILED: ' + $result['error'])
  }
}

# Resolve existing install (for uninstall / upgrade / shortcut naming)
$existing = Find-AppExe $Dir
if ($existing) {
  $AppExeName = $existing.Name
  $Exe = $existing.FullName
  $LnkDesktop = Join-Path $Desktop ([System.IO.Path]::GetFileNameWithoutExtension($AppExeName) + '.lnk')
  $LnkStart = Join-Path $StartMenu ([System.IO.Path]::GetFileNameWithoutExtension($AppExeName) + '.lnk')
}

# ---------------------------------------------------------------- uninstall
if ($Uninstall) {
  Write-Step 'Uninstalling...'
  $procName = if ($AppExeName) { [System.IO.Path]::GetFileNameWithoutExtension($AppExeName) } else { $null }
  $killed = Stop-App $procName
  Remove-Shortcuts
  $removed = $false
  if (Test-Path -LiteralPath $Dir) {
    try {
      Remove-Item -LiteralPath $Dir -Recurse -Force
      $removed = $true
    } catch {
      Finish $false 'uninstall' @{ error = ('Cannot remove folder: ' + $_.Exception.Message); stillPresent = $true }
      exit 1
    }
  }
  $stillThere = (Test-Path -LiteralPath $Dir) -or ($LnkDesktop -and (Test-Path -LiteralPath $LnkDesktop)) -or ($LnkStart -and (Test-Path -LiteralPath $LnkStart))
  if ($stillThere) {
    Finish $false 'uninstall' @{ error = 'Leftover files or shortcuts remain'; stillPresent = $true }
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
  Write-Step ('GitHub API unavailable, falling back to direct links: ' + $_.Exception.Message)
}

$assetName = $null
$assetUrl = $null
$expectSha = $null

function Parse-Sums([string]$Text, [string]$Name) {
  if (-not $Text) { return $null }
  foreach ($line in ($Text -split "`n")) {
    $t = $line.Trim()
    if ($t -match '^([0-9a-fA-F]{64})\s+\*?(.+)$') {
      $hash = $matches[1].ToLower()
      $file = $matches[2].Trim()
      if ($file -eq $Name) { return $hash }
    }
  }
  return $null
}

if ($release) {
  $asset = @($release.assets | Where-Object { $_.name -like 'niangao-pet-win32-x64-*.zip' })[0]
  if (-not $asset) { Finish $false 'install' @{ error = 'This release has no Windows x64 zip' }; exit 1 }
  $assetName = $asset.name
  $assetUrl = $asset.browser_download_url
  $Version = $release.tag_name
  Write-Step ('Release ' + $Version + ' asset ' + $assetName)
  $sumsAsset = @($release.assets | Where-Object { $_.name -eq 'SHA256SUMS.txt' })[0]
  if ($sumsAsset) {
    $expectSha = Parse-Sums (Get-Text $sumsAsset.browser_download_url) $assetName
    if (-not $expectSha) { $expectSha = Parse-Sums (Get-Text "https://github.com/$Repo/releases/latest/download/SHA256SUMS.txt") $assetName }
  }
} else {
  Write-Step 'Resolving latest release without the API...'
  $sumsText = Get-Text "https://github.com/$Repo/releases/latest/download/SHA256SUMS.txt"
  if ($sumsText) {
    foreach ($line in ($sumsText -split "`n")) {
      $t = $line.Trim()
      if ($t -match '^([0-9a-fA-F]{64})\s+\*?(niangao-pet-win32-x64-.+\.zip)$') {
        $expectSha = $matches[1].ToLower()
        $assetName = $matches[2].Trim()
      }
    }
  }
  if (-not $assetName) { Finish $false 'install' @{ error = 'Cannot resolve download URL; try the Releases page' }; exit 1 }
  $assetUrl = "https://github.com/$Repo/releases/latest/download/$assetName"
}

# ---------------------------------------------------------------- local zip
$LocalZip = $null
if ($ZipPath) {
  $LocalZip = [System.IO.Path]::GetFullPath($ZipPath)
  if (-not (Test-Path -LiteralPath $LocalZip)) { Finish $false 'install' @{ error = ('Local zip not found: ' + $LocalZip) }; exit 1 }
  $assetName = [System.IO.Path]::GetFileName($LocalZip)
  $assetUrl = $LocalZip
  $Version = 'local'
  $expectSha = $null
}

# ---------------------------------------------------------------- download
$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('niangao-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $tempRoot | Out-Null
$zipPath = Join-Path $tempRoot $assetName
$stage = Join-Path $tempRoot 'app'

try {
  if ($LocalZip) {
    Write-Step 'Using local package...'
    Copy-Item -LiteralPath $LocalZip -Destination $zipPath -Force
  } else {
    Write-Step 'Downloading (~140 MB)...'
    Invoke-Download $assetUrl $zipPath
  }
  $sizeMb = [Math]::Round((Get-Item -LiteralPath $zipPath).Length / 1MB, 1)
  Write-Step ('Downloaded ' + $sizeMb + ' MB, checking SHA-256...')

  $actualSha = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLower()
  if (-not $expectSha) { Write-Step 'No published checksum found; reporting computed hash only.' }
  if ($expectSha -and $actualSha -ne $expectSha) {
    Finish $false 'install' @{ error = 'SHA-256 mismatch, aborted'; expected = $expectSha; actual = $actualSha }
    exit 1
  }

  Write-Step 'Extracting...'
  Expand-Zip $zipPath $stage
  $packedExe = Find-AppExe $stage
  if (-not $packedExe) { Finish $false 'install' @{ error = 'No .exe found inside the package' }; exit 1 }

  $AppExeName = $packedExe.Name
  $Exe = Join-Path $Dir $AppExeName
  $LnkDesktop = Join-Path $Desktop ([System.IO.Path]::GetFileNameWithoutExtension($AppExeName) + '.lnk')
  $LnkStart = Join-Path $StartMenu ([System.IO.Path]::GetFileNameWithoutExtension($AppExeName) + '.lnk')

  Write-Step ('Installing to ' + $Dir)
  $null = Stop-App ([System.IO.Path]::GetFileNameWithoutExtension($AppExeName))
  if (Test-Path -LiteralPath $Dir) { Remove-Item -LiteralPath $Dir -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $Dir | Out-Null
  Get-ChildItem -LiteralPath $stage -Force | Move-Item -Destination $Dir -Force
  # Drop the "downloaded from the internet" mark so the first launch is not blocked
  Get-ChildItem -LiteralPath $Dir -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue
  New-Shortcuts

  $files = (Get-ChildItem -LiteralPath $Dir -Recurse -File | Measure-Object).Count
  $launched = $false
  if (-not $NoLaunch) {
    Write-Step 'Starting the pet...'
    Start-Process -FilePath $Exe -WorkingDirectory $Dir
    $procName = [System.IO.Path]::GetFileNameWithoutExtension($AppExeName)
    for ($i = 0; $i -lt 30; $i++) {
      Start-Sleep -Milliseconds 500
      $p = @(Get-Process -Name $procName -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 })
      if ($p.Count -gt 0) { $launched = $true; break }
    }
  }

  Finish $true 'install' ([ordered]@{
      files    = $files
      sha256   = $actualSha
      verified = [bool]$expectSha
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
