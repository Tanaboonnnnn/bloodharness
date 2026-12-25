#!/usr/bin/env pwsh
# Install bloodharness on Windows (PowerShell 7): download the release asset
# bloodharness-windows-x86_64.exe if published, otherwise build from source with the
# Blood 0.0.22 toolchain (PowerShell 7 + Clang 16+ + lld-link + MSVC Build Tools + Windows SDK).
[CmdletBinding()]
param(
    [switch]$FromSource,
    [string]$Version = "",
    [string]$InstallDir = "",
    [switch]$Help
)

$ErrorActionPreference = "Stop"
$Repo = "Tanaboonnnnn/bloodharness"
$Asset = "bloodharness-windows-x86_64.exe"

if ($Version -eq "latest") { $Version = "" }
if (-not $InstallDir) {
    $InstallDir = Join-Path $env:LOCALAPPDATA "bloodharness\bin"
}

function Show-Usage {
    @"
Usage: pwsh -File install.ps1 [-FromSource] [-Version vX.Y.Z] [-InstallDir DIR]

  -FromSource       build bloodharness from source (needs Blood 0.0.22 + Clang + MSVC Build Tools + Windows SDK)
  -Version vX.Y.Z   install a specific release instead of the latest
  -InstallDir DIR   install directory (default: %LOCALAPPDATA%\bloodharness\bin)
  -Help             show this help

Installs bloodharness.exe and prints a PATH hint.
"@
}

if ($Help) {
    Show-Usage
    exit 0
}

function Download-Release([string]$Url, [string]$Out) {
    try {
        Invoke-WebRequest -Uri $Url -OutFile $Out
        return $true
    } catch {
        return $false
    }
}

function Build-FromSource([string]$Out) {
    if (-not (Get-Command blood -ErrorAction SilentlyContinue)) {
        throw "blood is not on PATH. Install the Blood 0.0.22 toolchain first (PowerShell 7 + Clang 16+ + lld-link + MSVC Build Tools + Windows SDK), then rerun."
    }
    $src = $null
    $tmp = $null
    if ((Test-Path "package.blood") -and (Test-Path "src")) {
        $src = (Get-Location).Path
    } else {
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
            throw "-FromSource needs git (or run from a bloodharness checkout)"
        }
        $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("bloodharness-src-" + [guid]::NewGuid().ToString("N"))
        if ($Version) {
            git clone --depth 1 --branch $Version "https://github.com/$Repo.git" $tmp
        } else {
            git clone --depth 1 "https://github.com/$Repo.git" $tmp
        }
        if ($LASTEXITCODE -ne 0) { throw "git clone failed" }
        $src = $tmp
    }
    Push-Location $src
    try {
        & blood build bloodharness.main -o $Out
        if ($LASTEXITCODE -ne 0) { throw "blood build failed with exit code $LASTEXITCODE" }
    } finally {
        Pop-Location
        if ($tmp -and (Test-Path $tmp)) { Remove-Item -Recurse -Force $tmp }
    }
}

$tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("bloodharness-install-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
$built = Join-Path $tmpDir "bloodharness.exe"
try {
    $have = $false
    if (-not $FromSource) {
        if ($Version) {
            $url = "https://github.com/$Repo/releases/download/$Version/$Asset"
        } else {
            $url = "https://github.com/$Repo/releases/latest/download/$Asset"
        }
        Write-Host "Downloading $url"
        $have = Download-Release $url $built
        if (-not $have) {
            Write-Host "Release asset not available; building from source instead."
        }
    }
    if (-not $have) {
        Build-FromSource $built
    }
    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
    $dest = Join-Path $InstallDir "bloodharness.exe"
    Copy-Item -Path $built -Destination $dest -Force
    & $dest --version
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $parts = @()
    if ($userPath) { $parts = $userPath.Split(";") | Where-Object { $_ -ne "" } }
    if ($parts -notcontains $InstallDir) {
        Write-Host "Installed to $InstallDir, which is not on your user PATH. Add it with:"
        Write-Host "  [Environment]::SetEnvironmentVariable('Path', [Environment]::GetEnvironmentVariable('Path', 'User') + ';$InstallDir', 'User')"
        Write-Host "  `$env:Path = `"$InstallDir;`$env:Path`""
    }
} finally {
    if (Test-Path $tmpDir) { Remove-Item -Recurse -Force $tmpDir }
}
