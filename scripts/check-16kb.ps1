#Requires -Version 5.1
<#
.SYNOPSIS
  Fail if an APK's arm64 native libraries are not 16 KB page-size aligned.

.PARAMETER ApkPath
  APK to inspect. Defaults to the newest app-*-release.apk under
  build/app/outputs/flutter-apk, then the newest debug APK.

.PARAMETER NdkVersion
  Preferred NDK version for llvm-readelf. Falls back to the newest installed NDK.

.EXAMPLE
  ./scripts/check-16kb.ps1

.EXAMPLE
  ./scripts/check-16kb.ps1 -ApkPath build/app/outputs/flutter-apk/app-foss-debug.apk
#>
param(
    [string] $ApkPath = '',
    [string] $NdkVersion = '28.2.13676358'
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
$PageSize = [uint64] 16384
$MinElfAlign = [uint64] 0x4000

function Get-AndroidSdkDir {
    $candidates = @(
        $env:ANDROID_HOME,
        $env:ANDROID_SDK_ROOT
    )
    $localProps = Join-Path $RepoRoot (Join-Path 'android' 'local.properties')
    if (Test-Path $localProps) {
        $sdkLine = Get-Content $localProps | Where-Object { $_ -match '^sdk\.dir=' } | Select-Object -First 1
        if ($sdkLine) {
            $candidates += ($sdkLine -replace '^sdk\.dir=', '' -replace '\\\\', '\')
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $candidates += (Join-Path $env:LOCALAPPDATA 'Android\Sdk')
    }

    foreach ($candidate in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($candidate) -and (Test-Path $candidate)) {
            return (Resolve-Path $candidate).Path
        }
    }
    throw 'Android SDK not found. Set ANDROID_HOME or android/local.properties sdk.dir.'
}

function Get-NewestApk {
    $outDir = Join-Path $RepoRoot 'build/app/outputs/flutter-apk'
    if (-not (Test-Path $outDir)) {
        throw "No APK output directory at $outDir"
    }
    $release = Get-ChildItem $outDir -Filter 'app-*-release.apk' -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending
    if ($release) {
        return $release[0].FullName
    }
    $debug = Get-ChildItem $outDir -Filter 'app-*-debug.apk' -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending
    if ($debug) {
        return $debug[0].FullName
    }
    throw "No APK found under $outDir"
}

function Get-NdkHostTags {
    @(
        'windows-x86_64',
        'linux-x86_64',
        'darwin-x86_64',
        'darwin-arm64'
    )
}

function Find-NdkReadElf {
    param(
        [Parameter(Mandatory)]
        [string] $NdkDir
    )
    foreach ($tag in Get-NdkHostTags) {
        foreach ($name in @('llvm-readelf.exe', 'llvm-readelf')) {
            $candidate = Join-Path $NdkDir (Join-Path 'toolchains' (Join-Path 'llvm' (Join-Path 'prebuilt' (Join-Path $tag (Join-Path 'bin' $name)))))
            if (Test-Path $candidate) {
                return $candidate
            }
        }
    }

    return $null
}

function Get-ReadElfPath {
    param(
        [Parameter(Mandatory)]
        [string] $SdkDir,
        [Parameter(Mandatory)]
        [string] $PreferredNdk
    )
    $preferredDir = Join-Path $SdkDir (Join-Path 'ndk' $PreferredNdk)
    $preferred = Find-NdkReadElf -NdkDir $preferredDir
    if ($preferred) {
        return $preferred
    }
    $ndkRoot = Join-Path $SdkDir 'ndk'
    if (-not (Test-Path $ndkRoot)) {
        throw "NDK directory not found at $ndkRoot"
    }
    $newest = Get-ChildItem $ndkRoot -Directory | Sort-Object Name -Descending | Select-Object -First 1
    if (-not $newest) {
        throw "No NDK installations under $ndkRoot"
    }
    $fallback = Find-NdkReadElf -NdkDir $newest.FullName
    if (-not $fallback) {
        throw "llvm-readelf not found under $($newest.FullName)"
    }

    return $fallback
}

function Get-ZipAlignPath {
    param(
        [Parameter(Mandatory)]
        [string] $SdkDir
    )
    $buildTools = Join-Path $SdkDir 'build-tools'
    if (-not (Test-Path $buildTools)) {
        throw "Android build-tools not found at $buildTools"
    }
    $newest = Get-ChildItem $buildTools -Directory | Sort-Object Name -Descending | Select-Object -First 1
    if (-not $newest) {
        throw "No Android build-tools installed under $buildTools"
    }
    foreach ($name in @('zipalign.exe', 'zipalign')) {
        $zipalign = Join-Path $newest.FullName $name
        if (Test-Path $zipalign) {
            return $zipalign
        }
    }
    throw "zipalign not found under $($newest.FullName)"
}

function Convert-HexUInt64 {
    param(
        [Parameter(Mandatory)]
        [string] $Value
    )
    $hex = $Value
    if ($hex.StartsWith('0x') -or $hex.StartsWith('0X')) {
        $hex = $hex.Substring(2)
    }
    return [Convert]::ToUInt64($hex, 16)
}

if ([string]::IsNullOrWhiteSpace($ApkPath)) {
    $ApkPath = Get-NewestApk
} elseif (-not [System.IO.Path]::IsPathRooted($ApkPath)) {
    $ApkPath = Join-Path $RepoRoot $ApkPath
}
if (-not (Test-Path $ApkPath)) {
    throw "APK not found: $ApkPath"
}
$ApkPath = (Resolve-Path $ApkPath).Path

$sdkDir = Get-AndroidSdkDir
$readElf = Get-ReadElfPath -SdkDir $sdkDir -PreferredNdk $NdkVersion
$zipalign = Get-ZipAlignPath -SdkDir $sdkDir

Write-Host "16 KB check: $ApkPath"
Write-Host "llvm-readelf: $readElf"
Write-Host "zipalign: $zipalign"

Add-Type -AssemblyName System.IO.Compression.FileSystem
$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("nova-16kb-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempDir | Out-Null

$offenders = New-Object System.Collections.Generic.List[string]
$checkedLibs = 0

try {
    $zip = [System.IO.Compression.ZipFile]::OpenRead($ApkPath)
    try {
        $entries = $zip.Entries | Where-Object {
            $_.FullName -like 'lib/arm64-v8a/*.so'
        }
        if (-not $entries) {
            throw "No lib/arm64-v8a/*.so entries in $ApkPath"
        }
        foreach ($entry in $entries) {
            $checkedLibs++
            $dest = Join-Path $tempDir ([System.IO.Path]::GetFileName($entry.FullName))
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $dest, $true)
            $readOut = & $readElf -l $dest 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0) {
                $offenders.Add("$($entry.FullName): llvm-readelf failed")
                continue
            }
            $loadCount = 0
            foreach ($line in ($readOut -split "`r?`n")) {
                $trimmed = $line.Trim()
                if (-not $trimmed.StartsWith('LOAD')) {
                    continue
                }
                $parts = $trimmed -split '\s+'
                if ($parts.Count -lt 8) {
                    $offenders.Add("$($entry.FullName): unparsed LOAD line: $trimmed")
                    continue
                }
                $loadCount++
                $offset = Convert-HexUInt64 $parts[1]
                $vaddr = Convert-HexUInt64 $parts[2]
                $align = Convert-HexUInt64 $parts[$parts.Count - 1]
                if ($align -lt $MinElfAlign) {
                    $offenders.Add("$($entry.FullName): ELF LOAD align 0x$($align.ToString('X')) < 0x4000")
                    break
                }
                $delta = if ($offset -ge $vaddr) { $offset - $vaddr } else { $vaddr - $offset }
                if (($delta % $align) -ne 0) {
                    $offenders.Add("$($entry.FullName): ELF offset/vaddr incongruent with align 0x$($align.ToString('X'))")
                    break
                }
            }
            if ($loadCount -eq 0) {
                $offenders.Add("$($entry.FullName): no ELF LOAD segments found")
            }
        }
    } finally {
        $zip.Dispose()
    }

    $zipOut = & $zipalign -c -v 16384 $ApkPath 2>&1 | ForEach-Object { $_.ToString() }
    foreach ($line in $zipOut) {
        if ($line -notmatch 'lib/.+\.so') {
            continue
        }
        if ($line -match '\(BAD') {
            $offenders.Add("ZIP: $($line.Trim())")
        } elseif ($line -notmatch '\(OK') {
            $offenders.Add("ZIP: unexpected zipalign line: $($line.Trim())")
        }
    }
} finally {
    if (Test-Path $tempDir) {
        Remove-Item -Recurse -Force $tempDir
    }
}

if ($offenders.Count -gt 0) {
    Write-Host "16 KB check FAILED for $ApkPath" -ForegroundColor Red
    foreach ($item in $offenders) {
        Write-Host "  - $item" -ForegroundColor Red
    }
    exit 1
}

Write-Host "16 KB check passed: $checkedLibs arm64 libraries ELF-aligned and ZIP-aligned in $ApkPath" -ForegroundColor Green
exit 0
