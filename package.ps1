param(
    [string]$Version = "1.1.0"
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$dist = Join-Path $root 'dist'
$releaseDir = Join-Path $root 'release'
$stage = Join-Path $releaseDir "EarTrumpetMojo-v$Version-win-x64"
$zipPath = "$stage.zip"
$shaPath = "$zipPath.sha256"

if (-not (Test-Path (Join-Path $dist 'EarTrumpetMojo.exe'))) {
    throw "dist\EarTrumpetMojo.exe not found. Run build.cmd first."
}

New-Item -ItemType Directory -Force $releaseDir | Out-Null
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
if (Test-Path $zipPath) { Remove-Item -Force $zipPath }
New-Item -ItemType Directory -Force (Join-Path $stage 'assets') | Out-Null

$files = @(
    'EarTrumpetMojo.exe',
    'AudioBridge.dll',
    'CompilerRT.dll',
    'Globals.dll',
    'RuntimeGlobals.dll',
    'LLVMSupport.dll'
)
foreach ($f in $files) {
    Copy-Item -Force (Join-Path $dist $f) (Join-Path $stage $f)
}
Copy-Item -Force (Join-Path $dist 'assets\*') (Join-Path $stage 'assets')
Copy-Item -Force (Join-Path $root 'README.md') (Join-Path $stage 'README.md')
Copy-Item -Force (Join-Path $root 'LICENSE') (Join-Path $stage 'LICENSE')
Copy-Item -Force (Join-Path $root 'CHANGELOG.md') (Join-Path $stage 'CHANGELOG.md')

Compress-Archive -Path "$stage\*" -DestinationPath $zipPath -CompressionLevel Optimal
$hash = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash.ToLower()
"$hash  $(Split-Path -Leaf $zipPath)" | Set-Content -Path $shaPath -Encoding Ascii

# Verify portable extraction in an isolated temp folder (including Cyrillic & spaces in path!)
$verifyRoot = Join-Path $env:TEMP ("etm-verify-" + [guid]::NewGuid().ToString('N').Substring(0,8) + " проверка")
New-Item -ItemType Directory -Force $verifyRoot | Out-Null
try {
    Expand-Archive -Path $zipPath -DestinationPath $verifyRoot -Force
    Push-Location $verifyRoot
    try {
        $out = & (Join-Path $verifyRoot 'EarTrumpetMojo.exe') --dump 2>&1 | Out-String
    } finally {
        Pop-Location
    }
    if (-not ($out -match 'EarTrumpet Mojo Diagnostic Report')) {
        throw "Smoke verification failed: unexpected --dump output: $out"
    }
    Write-Output "Verified portable archive from Unicode path: $verifyRoot"
} finally {
    Remove-Item -Recurse -Force $verifyRoot -ErrorAction SilentlyContinue
}

Remove-Item -Recurse -Force $stage
$sizeMb = [math]::Round((Get-Item $zipPath).Length / 1MB, 2)
Write-Output "Release archive ready: $zipPath ($sizeMb MB)"
Write-Output "SHA-256: $hash"
