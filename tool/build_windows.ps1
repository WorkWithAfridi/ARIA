<#
  Builds a self-contained Windows release of Stillwave (docs/WINDOWS.md 8.2).

    pwsh tool/build_windows.ps1                  # release build
    pwsh tool/build_windows.ps1 -Ffmpeg C:\path\ffmpeg.exe
    pwsh tool/build_windows.ps1 -SkipFlutter     # only stage core + ffmpeg

  Stages build\windows_stage\{core,ffmpeg}, which windows\CMakeLists.txt then
  installs beside stillwave.exe. Nothing here is committed: build products,
  the jlink runtime and ffmpeg stay under build\.
#>
param(
  [string]$Ffmpeg = $env:STILLWAVE_FFMPEG,
  [string]$Jdk = $env:JAVA_HOME,
  [switch]$SkipFlutter,
  [string[]]$FlutterArgs = @()
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

function Find-JdkTool([string]$name) {
  if ($Jdk) {
    $p = Join-Path $Jdk "bin\$name.exe"
    if (Test-Path $p) { return $p }
  }
  $cmd = Get-Command $name -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  throw "$name not found. Set JAVA_HOME to a JDK 17 or newer."
}

# 1. The core.
& "$root\android\gradlew.bat" -p "$root\native\desktop" installDist --console=plain
if ($LASTEXITCODE -ne 0) { throw 'core build failed' }
$install = "$root\native\desktop\build\install\stillwave-core"

# 2. Stage jars and a trimmed runtime.
$stage = "$root\build\windows_stage"
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Force "$stage\core" | Out-Null
Copy-Item -Recurse "$install\lib" "$stage\core\lib"

$jdeps = Find-JdkTool 'jdeps'
$jlink = Find-JdkTool 'jlink'
$modules = & $jdeps --ignore-missing-deps --multi-release 17 --print-module-deps "$stage\core\lib\*" 2>$null
if ($LASTEXITCODE -ne 0 -or -not $modules) { $modules = 'java.base,java.logging,java.naming,java.net.http,java.xml' }
$modules = "$modules,jdk.httpserver,jdk.crypto.ec,jdk.unsupported,java.sql"
& $jlink --add-modules $modules --strip-debug --no-man-pages --no-header-files `
  --compress=zip-9 --output "$stage\core\runtime"
if ($LASTEXITCODE -ne 0) { throw 'jlink failed' }

# 3. ffmpeg for MP3 downloads (optional; without it downloads keep the m4a).
if ($Ffmpeg -and (Test-Path $Ffmpeg)) {
  New-Item -ItemType Directory -Force "$stage\ffmpeg" | Out-Null
  Copy-Item $Ffmpeg "$stage\ffmpeg\ffmpeg.exe"
} else {
  Write-Warning 'No ffmpeg.exe given (-Ffmpeg or STILLWAVE_FFMPEG): downloads will save m4a.'
}

# 4. The app.
if (-not $SkipFlutter) {
  flutter build windows --release @FlutterArgs
  if ($LASTEXITCODE -ne 0) { throw 'flutter build failed' }
  $out = "$root\build\windows\x64\runner\Release"
  Write-Host "Built $out"
  Write-Host ("core: {0:N1} MB" -f ((Get-ChildItem -Recurse "$out\core" | Measure-Object Length -Sum).Sum / 1MB))
}
