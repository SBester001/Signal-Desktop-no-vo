<#
.SYNOPSIS
Builds the patched Signal Desktop app and copies the installer back here.

WHY THIS SCRIPT EXISTS
- This project lives on E:, which is exFAT and cannot create the symlinks
  pnpm needs for workspace packages. The build therefore runs from a
  temporary NTFS copy.
- The build script needs a commit timestamp; SOURCE_DATE_EPOCH substitutes
  for Git metadata in the copy.
- Signal's Windows signing config is removed in the temporary copy only,
  because this machine has no Signal signing certificate/script.

USAGE
  .\build-local.ps1
  .\build-local.ps1 -CheckTypes
#>
param(
  [switch]$CheckTypes
)

$ErrorActionPreference = 'Stop'

function Assert-LastExitCode {
  param([string]$What)

  if ($LASTEXITCODE -ne 0) {
    throw "$What failed with exit code $LASTEXITCODE"
  }
}

function Invoke-Robocopy {
  param(
    [Parameter(Mandatory = $true)]
    [string[]]$RobocopyArgs,
    [Parameter(Mandatory = $true)]
    [string]$What
  )

  & robocopy @RobocopyArgs | Out-Host
  $code = $LASTEXITCODE
  if ($code -ge 8) {
    throw "$What failed with robocopy exit code $code"
  }
}

$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$projectRoot = (Resolve-Path -LiteralPath $projectRoot).Path

$nodeVersion = '24.24.0'
$pnpmVersion = '11.24.0'
$opencodeTemp = Join-Path $env:LOCALAPPDATA 'Temp\opencode'
$toolsRoot = Join-Path $opencodeTemp "node-$nodeVersion"
$nodeDir = Join-Path $toolsRoot "node-v$nodeVersion-win-x64"

if (-not (Test-Path -LiteralPath (Join-Path $nodeDir 'node.exe'))) {
  Write-Host "Downloading Node $nodeVersion..."
  New-Item -ItemType Directory -Force -Path $toolsRoot | Out-Null
  $zip = Join-Path $toolsRoot 'node.zip'
  Invoke-WebRequest -Uri "https://nodejs.org/dist/v$nodeVersion/node-v$nodeVersion-win-x64.zip" -OutFile $zip
  Expand-Archive -LiteralPath $zip -DestinationPath $toolsRoot -Force
}

# pnpm.cmd is used instead of pnpm.ps1 because PowerShell execution policy
# usually blocks the generated .ps1 shim.
$env:PATH = "$nodeDir;$env:PATH"
$pnpmCmd = Join-Path $nodeDir 'pnpm.cmd'

if (-not (Test-Path -LiteralPath $pnpmCmd)) {
  Write-Host "Preparing pnpm $pnpmVersion..."
  & (Join-Path $nodeDir 'corepack.cmd') enable
  Assert-LastExitCode 'corepack enable'
  & (Join-Path $nodeDir 'corepack.cmd') prepare "pnpm@$pnpmVersion" --activate
  Assert-LastExitCode 'corepack prepare'
}

$actualNode = & (Join-Path $nodeDir 'node.exe') --version
if ($actualNode -ne "v$nodeVersion") {
  throw "Expected Node v$nodeVersion, got $actualNode"
}
$actualPnpm = & $pnpmCmd --version
if ($actualPnpm -ne $pnpmVersion) {
  throw "Expected pnpm $pnpmVersion, got $actualPnpm"
}

$buildDir = Join-Path $opencodeTemp 'signal-build'
Write-Host "Syncing source to temporary NTFS build dir: $buildDir"

# /MIR keeps stale generated files out of the build copy, while node_modules,
# release output and Git metadata stay untouched there.
Invoke-Robocopy -RobocopyArgs @(
  $projectRoot,
  $buildDir,
  '/MIR',
  '/XD', 'node_modules', 'release', '.git',
  '/NFL', '/NDL', '/NJH', '/NJS', '/NP'
) -What 'Source sync'

# Remove Signal's certificate info in the temporary copy only. This makes
# scripts/sign-windows.mts return early instead of demanding a signing script.
$packageJson = Join-Path $buildDir 'package.json'
$raw = [IO.File]::ReadAllText($packageJson)
$patched = $raw -replace '(?m)^\s*"certificateSubjectName"\s*:\s*"[^"]*"\s*,?\r?\n', ''
$patched = $patched -replace '(?m)^\s*"certificateSha1"\s*:\s*"[^"]*"\s*,?\r?\n', ''
$patched = $patched -replace '(?m)^\s*"publisherName"\s*:\s*"[^"]*"\s*,?\r?\n', ''
if ($patched -ne $raw) {
  [IO.File]::WriteAllText(
    $packageJson,
    $patched,
    [Text.UTF8Encoding]::new($false)
  )
  Write-Host 'Disabled Windows signing in the temporary build copy.'
}

$buildRelease = Join-Path $buildDir 'release'
if (Test-Path -LiteralPath $buildRelease) {
  Remove-Item -LiteralPath $buildRelease -Recurse -Force
}

Push-Location $buildDir
try {
  Write-Host 'Installing dependencies in the temporary build copy...'
  & $pnpmCmd install --frozen-lockfile
  Assert-LastExitCode 'pnpm install'

  # The copied tree has no .git directory, so the build script's
  # `git show -s --format=%ct` call needs a substitute.
  $env:SOURCE_DATE_EPOCH = ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds()).ToString()

  Write-Host 'Building...'
  & $pnpmCmd build
  Assert-LastExitCode 'pnpm build'

  if ($CheckTypes) {
    # fs-xattr is an optional macOS-only native dependency that cannot be
    # installed on this Windows host. The stub is for typechecking only.
    $stub = Join-Path $buildDir 'ts\fs-xattr-stub.d.ts'
    $stubContent = @'
declare module 'fs-xattr' {
  export function setAttribute(
    path: string,
    name: string,
    value: string
  ): Promise<void>;
}
'@
    [IO.File]::WriteAllText(
      $stub,
      $stubContent,
      [Text.UTF8Encoding]::new($false)
    )

    Write-Host 'Running typecheck...'
    & $pnpmCmd check:types
    Assert-LastExitCode 'pnpm check:types'
  }
}
finally {
  Pop-Location
}

$targetRelease = Join-Path $projectRoot 'release'
Write-Host "Copying artifacts back to $targetRelease"
Invoke-Robocopy -RobocopyArgs @(
  $buildRelease,
  $targetRelease,
  '/E',
  '/NFL', '/NDL', '/NJH', '/NJS', '/NP'
) -What 'Artifact copy'

$installer = Get-ChildItem -LiteralPath $targetRelease -Filter '*.exe' |
  Sort-Object LastWriteTime -Descending |
  Select-Object -First 1

Write-Host ''
Write-Host 'Build complete.'
if ($installer) {
  Write-Host "Installer: $($installer.FullName)"
  Write-Host ('Size: {0:N1} MB' -f ($installer.Length / 1MB))
}
