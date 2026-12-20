# Runs every analyse, format and test step before a release. Mirror of
# check.sh: keep the two in step. Stops at the first failure.
# Compatible with Windows PowerShell 5.1.
$ErrorActionPreference = 'Stop'

$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

function Write-Step {
    param([string]$Title)
    Write-Host ''
    Write-Host "==> $Title"
}

# Runs a native command in $Directory (relative to the repo root) and throws if
# it exits non-zero.
function Invoke-Native {
    param(
        [string]$Directory,
        [string]$Command,
        [string[]]$Arguments
    )
    Push-Location (Join-Path $Root $Directory)
    # Windows PowerShell 5.1 turns native stderr into a terminating error under
    # 'Stop' when output is redirected (e.g. `*> check.log`), so a passing run
    # would report FAILED. Pass or fail is decided on the exit code alone.
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $Command @Arguments
        $code = $LASTEXITCODE
        $ErrorActionPreference = $previous
        if ($code -ne 0) {
            throw "$Command $($Arguments -join ' ') failed with exit code $code (in $Directory)"
        }
    }
    finally {
        $ErrorActionPreference = $previous
        Pop-Location
    }
}

# The postgres_test password, read from docker-compose.yaml so that file stays
# the only place it is written. Never printed.
function Get-ComposePassword {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $json = & docker compose -f (Join-Path $Root 'bustracker_server/docker-compose.yaml') config --format json
        if ($LASTEXITCODE -ne 0) { throw "docker compose config failed with exit code $LASTEXITCODE" }
        $password = $json | & dart (Join-Path $Root 'tool/compose_password.dart') postgres_test
        if ($LASTEXITCODE -ne 0) { throw "compose_password.dart failed with exit code $LASTEXITCODE" }
        return ($password -join '')
    }
    finally {
        $ErrorActionPreference = $previous
    }
}

# Directories whose Dart files must be formatted. Generated code is filtered
# out below because `dart format` has no exclude option.
$FormatDirs = @(
    'bustracker_core',
    'bustracker_lab',
    'bustracker_server/lib',
    'bustracker_server/test',
    'bustracker_server/bin',
    'bustracker_flutter/lib',
    'bustracker_flutter/test'
)

$ExcludePatterns = @(
    '(^|/)(\.dart_tool|build)/',
    '(^|/)lib/src/generated/',
    '\.g\.dart$',
    '\.freezed\.dart$',
    '(^|/)(app\.locator|app\.router|serverpod_test_tools)\.dart$'
)

function Test-DartFormat {
    $files = @()
    foreach ($dir in $FormatDirs) {
        $full = Join-Path $Root $dir
        if (-not (Test-Path -LiteralPath $full -PathType Container)) {
            Write-Host "note: $dir does not exist, skipping"
            continue
        }
        $files += @(
            Get-ChildItem -LiteralPath $full -Recurse -File -Filter '*.dart' |
                ForEach-Object { $_.FullName.Substring($Root.Length + 1).Replace('\', '/') } |
                Where-Object {
                    $path = $_
                    $excluded = $false
                    foreach ($pattern in $ExcludePatterns) {
                        if ($path -match $pattern) { $excluded = $true }
                    }
                    -not $excluded
                }
        )
    }
    $files = @($files | Sort-Object)

    Write-Host "$($files.Count) Dart files"
    if ($files.Count -eq 0) { return }

    # Batches keep the command line under the Windows length limit.
    $batch = 100
    for ($i = 0; $i -lt $files.Count; $i += $batch) {
        $last = [Math]::Min($i + $batch, $files.Count) - 1
        $chunk = @($files[$i..$last])
        Invoke-Native '.' 'dart' (@('format', '--output=none', '--set-exit-if-changed') + $chunk)
    }
}

try {
    Write-Step 'dart pub get (workspace root)'
    Invoke-Native '.' 'dart' @('pub', 'get')

    Write-Step 'dart format (generated code excluded)'
    Test-DartFormat

    foreach ($pkg in @('bustracker_core', 'bustracker_lab', 'bustracker_server')) {
        Write-Step "dart analyze --fatal-infos: $pkg"
        Invoke-Native $pkg 'dart' @('analyze', '--fatal-infos')
    }

    Write-Step 'flutter analyze --fatal-infos: bustracker_flutter'
    Invoke-Native 'bustracker_flutter' 'flutter' @('analyze', '--fatal-infos')

    Write-Step 'docker compose up postgres_test'
    Invoke-Native '.' 'docker' @('compose', '-f', 'bustracker_server/docker-compose.yaml', 'up', '-d', '--wait', 'postgres_test')

    Write-Step 'dart test: bustracker_core'
    Invoke-Native 'bustracker_core' 'dart' @('test')

    if (Test-Path -LiteralPath (Join-Path $Root 'bustracker_lab/test') -PathType Container) {
        Write-Step 'dart test: bustracker_lab'
        Invoke-Native 'bustracker_lab' 'dart' @('test')
    }

    Write-Step 'dart test: bustracker_server'
    # A fresh clone has no git-ignored config/passwords.yaml, and test.yaml
    # carries no database password. Take it from docker-compose.yaml via the
    # environment, which overrides the file.
    $setPassword = -not (Test-Path -LiteralPath (Join-Path $Root 'bustracker_server/config/passwords.yaml'))
    try {
        if ($setPassword) {
            Write-Host 'note: no bustracker_server/config/passwords.yaml, using the postgres_test password from docker-compose.yaml'
            $env:SERVERPOD_DATABASE_PASSWORD = Get-ComposePassword
        }
        Invoke-Native 'bustracker_server' 'dart' @('test')
    }
    finally {
        if ($setPassword) { Remove-Item Env:SERVERPOD_DATABASE_PASSWORD -ErrorAction SilentlyContinue }
    }

    Write-Step 'flutter test: bustracker_flutter'
    Invoke-Native 'bustracker_flutter' 'flutter' @('test')

    # The web target compiles separately from the tests, so a dart:io import or
    # a plugin without a web implementation only shows up here.
    Write-Step 'flutter build web: bustracker_flutter'
    Invoke-Native 'bustracker_flutter' 'flutter' @('build', 'web', '--release')

    Write-Host ''
    Write-Host 'All checks passed.'
}
catch {
    Write-Host ''
    Write-Host "FAILED: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
