<#
  Builds a self-contained Windows release of ARIA (docs/WINDOWS.md 8.2).

    pwsh tool/build_windows.ps1                  # release build
    pwsh tool/build_windows.ps1 -Ffmpeg C:\path\ffmpeg.exe
    pwsh tool/build_windows.ps1 -SkipFlutter     # only stage core + ffmpeg
    pwsh tool/build_windows.ps1 -Installer -Zip  # also build the setup .exe and a portable zip

  Signing is optional and only through the environment, never committed:
    ARIA_SIGN_PFX / ARIA_SIGN_PASSWORD  (signtool, SHA-256, timestamped)

  Stages build\windows_stage\{core,ffmpeg}, which windows\CMakeLists.txt then
  installs beside aria.exe. Nothing here is committed: build products,
  the jlink runtime and ffmpeg stay under build\.
#>
param(
  [string]$Ffmpeg = $env:ARIA_FFMPEG,
  [string]$Jdk = $env:JAVA_HOME,
  [switch]$SkipFlutter,
  [switch]$Installer,
  [switch]$Zip,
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
$install = "$root\native\desktop\build\install\aria-core"

# 2. Stage jars and a trimmed runtime. A failed jlink must not leave a
# half-built stage behind: the build would bundle jars without a runtime.
$stage = "$root\build\windows_stage"
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Force "$stage\core" | Out-Null
Copy-Item -Recurse "$install\lib" "$stage\core\lib"
trap { if (-not (Test-Path "$stage\core\runtime")) { Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue }; break }

$jdeps = Find-JdkTool 'jdeps'
$jlink = Find-JdkTool 'jlink'
$modules = & $jdeps --ignore-missing-deps --multi-release 17 --print-module-deps "$stage\core\lib\*" 2>$null
if ($LASTEXITCODE -ne 0 -or -not $modules) { $modules = 'java.base,java.logging,java.naming,java.net.http,java.xml' }
$modules = "$modules,jdk.httpserver,jdk.crypto.ec,jdk.unsupported,java.sql"
& $jlink --add-modules $modules --strip-debug --no-man-pages --no-header-files `
  --compress=zip-9 --output "$stage\core\runtime"
if ($LASTEXITCODE -ne 0) { throw 'jlink failed' }

# 3. Optional FFmpeg for remuxing originals and converting downloads to MP3.
if ($Ffmpeg -and (Test-Path $Ffmpeg)) {
  New-Item -ItemType Directory -Force "$stage\ffmpeg" | Out-Null
  Copy-Item $Ffmpeg "$stage\ffmpeg\ffmpeg.exe"
} else {
  Write-Warning 'No ffmpeg.exe given (-Ffmpeg or ARIA_FFMPEG): downloads will keep the source container.'
}

# 4. The app.
if (-not $SkipFlutter) {
  flutter build windows --release @FlutterArgs
  if ($LASTEXITCODE -ne 0) { throw 'flutter build failed' }
  $out = "$root\build\windows\x64\runner\Release"
  Write-Host "Built $out"
  Write-Host ("core: {0:N1} MB" -f ((Get-ChildItem -Recurse "$out\core" | Measure-Object Length -Sum).Sum / 1MB))
}

# 5. Sign (optional). The certificate and password come from the environment.
function Sign-File([string]$path) {
  if (-not $env:ARIA_SIGN_PFX) { return }
  $signtool = (Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\signtool.exe" -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending | Select-Object -First 1).FullName
  if (-not $signtool) { throw 'signtool.exe not found (Windows SDK).' }
  & $signtool sign /fd SHA256 /f $env:ARIA_SIGN_PFX /p $env:ARIA_SIGN_PASSWORD `
    /tr http://timestamp.digicert.com /td SHA256 $path
  if ($LASTEXITCODE -ne 0) { throw "signing failed: $path" }
}

$versionLine = Select-String -Path "$root\pubspec.yaml" -Pattern '^version:\s*(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)(?:\+\d+)?\s*$'
if (-not $versionLine) { throw 'Invalid version in pubspec.yaml.' }
$version = $versionLine.Matches[0].Groups[1].Value
$release = "$root\build\windows\x64\runner\Release"
if (-not $SkipFlutter) {
  Sign-File "$release\aria.exe"
  if ($Zip) {
    New-Item -ItemType Directory -Force "$root\build\installer" | Out-Null
    $zipPath = "$root\build\installer\ARIA-$version-windows-x64.zip"
    if (Test-Path $zipPath) { Remove-Item $zipPath }
    Compress-Archive -Path "$release\*" -DestinationPath $zipPath -CompressionLevel Optimal
    Write-Host "Portable: $zipPath"
  }
  if ($Installer) {
    $iscc = (Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source
    if (-not $iscc) {
      foreach ($dir in "${env:ProgramFiles(x86)}\Inno Setup 6", "$env:ProgramFiles\Inno Setup 6", "$env:LOCALAPPDATA\Programs\Inno Setup 6") {
        if (Test-Path "$dir\ISCC.exe") { $iscc = "$dir\ISCC.exe"; break }
      }
    }
    if (-not $iscc) { throw 'Inno Setup 6 not found (winget install JRSoftware.InnoSetup).' }
    & $iscc "/DAppVersion=$version" "/DSourceDir=$release" "/DOutputDir=$root\build\installer" "$root\installer\aria.iss"
    if ($LASTEXITCODE -ne 0) { throw 'installer build failed' }
    $setup = "$root\build\installer\ARIA-$version-windows-x64-setup.exe"
    Sign-File $setup
    Write-Host ("Installer: {0} ({1:N0} MB)" -f $setup, ((Get-Item $setup).Length / 1MB))
  }
}
