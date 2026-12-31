#Requires -Version 5.1
<#
.SYNOPSIS
  Bump semver (+ build) in pubspec.yaml, update CHANGELOG, verify, build release
  APK, commit, tag, and push.

.EXAMPLE
  ./scripts/release.ps1

.EXAMPLE
  ./scripts/release.ps1 -DryRun

.EXAMPLE
  ./scripts/release.ps1 -Bump minor -Message "Settings hubs and open_app fix"

.EXAMPLE
  ./scripts/release.ps1 -NoPush -SkipBuild

.EXAMPLE
  ./scripts/release.ps1 -Flavor foss
#>
param(
    [ValidateSet('patch', 'minor', 'major')]
    [string] $Bump = 'patch',

    [string] $Message = '',

    [ValidateSet('play', 'foss')]
    [string] $Flavor = 'play',

    [switch] $DryRun,
    [switch] $NoPush,
    [switch] $SkipTests,
    [switch] $SkipBuild,
    [switch] $Skip16KbCheck,
    [switch] $AppBundle
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
Set-Location $RepoRoot

function Write-Step([string] $Text) {
    Write-Host "==> $Text" -ForegroundColor Cyan
}

function Invoke-OrPrint {
    param(
        [Parameter(Mandatory)]
        [string[]] $Command,

        [Parameter(Mandatory)]
        [string] $Description
    )
    $joined = $Command -join ' '
    if ($DryRun) {
        Write-Host "[dry-run] $Description`: $joined" -ForegroundColor Yellow
        return
    }
    Write-Step $Description
    & $Command[0] @($Command[1..($Command.Length - 1)])
    if ($null -ne $LASTEXITCODE -and $LASTEXITCODE -ne 0) {
        throw "Command failed ($LASTEXITCODE): $joined"
    }
}

function Get-PubspecVersion {
    $pubspecPath = Join-Path $RepoRoot 'pubspec.yaml'
    $content = Get-Content $pubspecPath -Raw
    # Accept MAJOR.MINOR.PATCH or MAJOR.MINOR.PATCH+BUILD
    if ($content -notmatch '(?m)^version:\s*(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?') {
        throw 'Could not parse version from pubspec.yaml (expected MAJOR.MINOR.PATCH[+BUILD])'
    }

    $build = if ($Matches[4]) { [int] $Matches[4] } else { 0 }

    return [pscustomobject]@{
        Major       = [int] $Matches[1]
        Minor       = [int] $Matches[2]
        Patch       = [int] $Matches[3]
        Build       = $build
        Version     = "$($Matches[1]).$($Matches[2]).$($Matches[3])"
        Full        = if ($Matches[4]) {
            "$($Matches[1]).$($Matches[2]).$($Matches[3])+$($Matches[4])"
        } else {
            "$($Matches[1]).$($Matches[2]).$($Matches[3])"
        }
        PubspecPath = $pubspecPath
    }
}

function Set-PubspecVersion {
    param(
        [Parameter(Mandatory)]
        [string] $NewFull
    )
    $pubspecPath = Join-Path $RepoRoot 'pubspec.yaml'
    $content = Get-Content $pubspecPath -Raw
    $updated = [regex]::Replace(
        $content,
        '(?m)^version:\s*.+$',
        "version: $NewFull"
    )
    if ($DryRun) {
        Write-Host "[dry-run] pubspec.yaml version -> $NewFull" -ForegroundColor Yellow
        return
    }
    # Preserve trailing newline style used by Flutter pubspecs
    if (-not $updated.EndsWith("`n")) {
        $updated += "`n"
    }
    [System.IO.File]::WriteAllText($pubspecPath, $updated)
}

function Ensure-Changelog {
    $changelogPath = Join-Path $RepoRoot 'CHANGELOG.md'
    if (Test-Path $changelogPath) {
        return $changelogPath
    }
    if ($DryRun) {
        Write-Host '[dry-run] Would create CHANGELOG.md with [Unreleased]' -ForegroundColor Yellow
        return $changelogPath
    }
    Write-Step 'Creating CHANGELOG.md'
    $seed = @"
# Changelog

All notable changes to Nova Assistant are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

"@
    [System.IO.File]::WriteAllText($changelogPath, $seed)

    return $changelogPath
}

function Add-ChangelogEntry {
    param(
        [Parameter(Mandatory)]
        [string] $Version,

        [Parameter(Mandatory)]
        [string] $Date,

        [Parameter(Mandatory)]
        [string] $Bullet
    )
    $changelogPath = Ensure-Changelog
    if (-not (Test-Path $changelogPath) -and -not $DryRun) {
        throw 'CHANGELOG.md not found'
    }
    $entry = @"
## [$Version] - $Date

### Changed

- $Bullet

"@
    if ($DryRun) {
        Write-Host "[dry-run] Prepend to CHANGELOG.md:`n$entry" -ForegroundColor Yellow
        return
    }
    $existing = Get-Content $changelogPath -Raw
    if ($existing -notmatch '(?s)## \[Unreleased\]') {
        throw 'CHANGELOG.md must contain an ## [Unreleased] section'
    }
    $updated = $existing -replace '(## \[Unreleased\]\s*)', "`$1`n$entry"
    if (-not $updated.EndsWith("`n")) {
        $updated += "`n"
    }
    [System.IO.File]::WriteAllText($changelogPath, $updated)
}

function Add-FastlaneChangelog {
    param(
        [Parameter(Mandatory)]
        [int] $VersionCode,

        [Parameter(Mandatory)]
        [string] $Bullet
    )
    $dir = Join-Path $RepoRoot 'fastlane\metadata\android\en-US\changelogs'
    $path = Join-Path $dir "$VersionCode.txt"
    $text = $Bullet.Trim()
    if ($text.Length -gt 500) {
        $text = $text.Substring(0, 500)
    }
    if (-not $text.EndsWith("`n")) {
        $text += "`n"
    }
    # Keep a pre-written listing changelog (e.g. fastlane/.../changelogs/9.txt)
    # instead of replacing it with the default "vX.Y.Z" release message.
    if ((Test-Path $path) -and [string]::IsNullOrWhiteSpace($Bullet) -eq $false) {
        $existing = (Get-Content $path -Raw).Trim()
        $defaultBullet = $Bullet.Trim() -match '^v\d+\.\d+\.\d+$'
        if ($existing.Length -gt 0 -and $defaultBullet) {
            if ($DryRun) {
                Write-Host "[dry-run] Keep existing F-Droid changelog $path" -ForegroundColor Yellow
                return $path
            }
            Write-Step "Keeping existing F-Droid changelog $path"
            return $path
        }
    }
    if ($DryRun) {
        Write-Host "[dry-run] Write F-Droid changelog ${path}:`n$text" -ForegroundColor Yellow
        return $path
    }
    if (-not (Test-Path $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    [System.IO.File]::WriteAllText($path, $text)

    return $path
}

function Test-CleanWorkingTree {
    $status = git status --porcelain
    if ([string]::IsNullOrWhiteSpace($status)) {
        return
    }
    if ($DryRun) {
        Write-Host '[dry-run] Working tree is not clean (would abort in real run):' -ForegroundColor Yellow
        Write-Host $status
        return
    }
    throw "Working tree is not clean. Commit or stash changes before releasing.`n$status"
}

function Test-TagAvailable {
    param(
        [Parameter(Mandatory)]
        [string] $Tag
    )
    $local = git tag -l $Tag
    if ($local) {
        throw "Tag already exists locally: $Tag"
    }
    if ($DryRun) {
        Write-Host "[dry-run] Would check remote for tag $Tag" -ForegroundColor Yellow
        return
    }
    git fetch --tags origin 2>$null | Out-Null
    $remote = git ls-remote --tags origin "refs/tags/$Tag"
    if ($remote) {
        throw "Tag already exists on remote: $Tag"
    }
}

# --- main ---
Write-Step "Release bump: $Bump"

Test-CleanWorkingTree

$current = Get-PubspecVersion
$major = $current.Major
$minor = $current.Minor
$patch = $current.Patch
$build = $current.Build + 1

switch ($Bump) {
    'major' {
        $major++
        $minor = 0
        $patch = 0
    }
    'minor' {
        $minor++
        $patch = 0
    }
    'patch' {
        $patch++
    }
}

$newVersion = "$major.$minor.$patch"
$newFull = "$newVersion+$build"
$tag = "v$newVersion"
$date = Get-Date -Format 'yyyy-MM-dd'

if ([string]::IsNullOrWhiteSpace($Message)) {
    $Message = "v$newVersion"
}

Write-Host "Current: $($current.Full)"
Write-Host "New:     $newFull"
Write-Host "Tag:     $tag"

Test-TagAvailable -Tag $tag

Set-PubspecVersion -NewFull $newFull
Add-ChangelogEntry -Version $newVersion -Date $date -Bullet $Message
$fastlaneChangelog = Add-FastlaneChangelog -VersionCode $build -Bullet $Message

Invoke-OrPrint -Command @('flutter', 'pub', 'get') -Description 'flutter pub get'
Invoke-OrPrint -Command @('flutter', 'analyze') -Description 'flutter analyze'

if (-not $SkipTests) {
    Invoke-OrPrint -Command @('flutter', 'test') -Description 'flutter test'
} elseif ($DryRun) {
    Write-Host '[dry-run] Skipping flutter test (-SkipTests)' -ForegroundColor Yellow
}

if (-not $SkipBuild) {
    if ($AppBundle) {
        Invoke-OrPrint `
            -Command @(
                'flutter', 'build', 'appbundle', '--release',
                '--flavor', $Flavor,
                '--no-tree-shake-icons'
            ) `
            -Description "flutter build appbundle --release --flavor $Flavor"
    } else {
        Invoke-OrPrint `
            -Command @(
                'flutter', 'build', 'apk', '--release',
                '--flavor', $Flavor,
                '--target-platform', 'android-arm64',
                '--no-tree-shake-icons'
            ) `
            -Description "flutter build apk --release --flavor $Flavor (arm64)"
    }
} elseif ($DryRun) {
    Write-Host '[dry-run] Skipping release build (-SkipBuild)' -ForegroundColor Yellow
}

if (-not $SkipBuild -and -not $AppBundle -and -not $Skip16KbCheck) {
    $releaseApk = Join-Path $RepoRoot "build\app\outputs\flutter-apk\app-$Flavor-release.apk"
    Invoke-OrPrint `
        -Command @(
            'powershell', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
            (Join-Path $PSScriptRoot 'check-16kb.ps1'),
            '-ApkPath', $releaseApk
        ) `
        -Description "16 KB page-size check $releaseApk"
} elseif ($DryRun -and $Skip16KbCheck) {
    Write-Host '[dry-run] Skipping 16 KB check (-Skip16KbCheck)' -ForegroundColor Yellow
} elseif ($DryRun -and $AppBundle) {
    Write-Host '[dry-run] Skipping 16 KB check (app bundle build)' -ForegroundColor Yellow
} elseif ($DryRun -and $SkipBuild) {
    Write-Host '[dry-run] Skipping 16 KB check (-SkipBuild)' -ForegroundColor Yellow
}

$commitMsg = "chore(release): v$newVersion"
$gitAddArgs = @('git', 'add', 'pubspec.yaml', 'CHANGELOG.md')
if ($fastlaneChangelog -and (Test-Path $fastlaneChangelog)) {
    $gitAddArgs += $fastlaneChangelog
} elseif ($DryRun -and $fastlaneChangelog) {
    $gitAddArgs += $fastlaneChangelog
}
Invoke-OrPrint -Command $gitAddArgs -Description 'git add'
Invoke-OrPrint -Command @('git', 'commit', '-m', $commitMsg) -Description 'git commit'
Invoke-OrPrint -Command @('git', 'tag', '-a', $tag, '-m', $tag) -Description 'git tag'

if ($NoPush) {
    if ($DryRun) {
        Write-Host '[dry-run] Skipping push (-NoPush)' -ForegroundColor Yellow
    } else {
        Write-Host 'Skipping push (-NoPush). Run manually:' -ForegroundColor Green
        Write-Host '  git push origin HEAD'
        Write-Host "  git push origin $tag"
    }
} else {
    Invoke-OrPrint -Command @('git', 'push', 'origin', 'HEAD') -Description 'git push branch'
    Invoke-OrPrint -Command @('git', 'push', 'origin', $tag) -Description 'git push tag'
}

if (-not $SkipBuild -and -not $DryRun) {
    if ($AppBundle) {
        $artifact = Join-Path $RepoRoot "build\app\outputs\bundle\${Flavor}Release\app-$Flavor-release.aab"
    } else {
        $artifact = Join-Path $RepoRoot "build\app\outputs\flutter-apk\app-$Flavor-release.apk"
    }
    if (Test-Path $artifact) {
        Write-Host "Artifact: $artifact" -ForegroundColor Green
    } else {
        Write-Host "Expected artifact not found: $artifact" -ForegroundColor Yellow
    }
}

Write-Host "Release $tag complete." -ForegroundColor Green
