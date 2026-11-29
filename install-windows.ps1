param(
  [switch]$SkipTests,
  [switch]$NoLaunch
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location -LiteralPath $root

function Step([string]$text) {
  Write-Host ""
  Write-Host ("== " + $text) -ForegroundColor Cyan
}

Step "Node / npm"
$nodeVersion = (& node --version) 2>$null
if (-not $nodeVersion) { throw "Node.js not found. Install Node.js 22 or 24 LTS first." }
Write-Host ("node " + $nodeVersion)
$major = [int](($nodeVersion.TrimStart('v').Split('.'))[0])
if ($major -gt 24) { throw "Electron packaging needs Node 22 or 24. Current major: $major" }
Write-Host ("npm " + (& npm --version))

Step "Install locked dependencies (npm ci)"
& npm ci
if ($LASTEXITCODE -ne 0) { throw "npm ci failed. Keep the console output for diagnosis." }

Step "Preflight"
& npm run preflight
if ($LASTEXITCODE -ne 0) { throw "preflight failed." }

if (-not $SkipTests) {
  Step "Static gates (check)"
  & npm run check
  if ($LASTEXITCODE -ne 0) { throw "npm run check failed." }
}

Step "Build Windows x64 app (package:win)"
& npm run package:win
if ($LASTEXITCODE -ne 0) { throw "package:win failed. See release\build.log" }

$release = Join-Path $root 'release'
$exe = Get-ChildItem -LiteralPath $release -Recurse -Filter '*.exe' -ErrorAction SilentlyContinue |
  Where-Object { $_.FullName -match 'ready-to-run' } |
  Sort-Object LastWriteTime -Descending |
  Select-Object -First 1
if (-not $exe) { throw "No ready-to-run EXE found under release\. See release\build.log" }

Step "Installed"
Write-Host $exe.FullName
Write-Host "Keep the whole folder; do not move the EXE alone."

if (-not $NoLaunch) {
  Start-Process -FilePath $exe.FullName -WorkingDirectory $exe.DirectoryName
  Write-Host "Launched. Right-click the pet for the menu; open the hut for the 3D game."
}
