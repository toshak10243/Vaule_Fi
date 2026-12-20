param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("validate", "up", "down", "down-to-zero", "status", "roundtrip", "sqlc")]
    [string]$Action,

    [string]$DatabaseUrl = $env:DATABASE_URL
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$serverDir = Split-Path -Parent $scriptDir
$migrationsDir = Join-Path $serverDir "db\migrations"

if ($Action -eq "sqlc") {
    Push-Location $serverDir
    try {
        sqlc generate
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    } finally {
        Pop-Location
    }
    exit 0
}

if ($Action -eq "validate") {
    goose -dir $migrationsDir validate
    exit $LASTEXITCODE
}

if (-not $DatabaseUrl) {
    $envFile = Join-Path $serverDir ".env"
    if (Test-Path $envFile) {
        Get-Content $envFile | ForEach-Object {
            if ($_ -match '^\s*DATABASE_URL\s*=\s*(.+)\s*$') {
                $DatabaseUrl = $Matches[1].Trim().Trim('"').Trim("'")
            }
        }
    }
}

if (-not $DatabaseUrl) {
    Write-Error "DATABASE_URL is not set. Pass -DatabaseUrl or configure server/.env."
    exit 1
}

# Never print $DatabaseUrl or credentials.
switch ($Action) {
    "up" {
        goose -dir $migrationsDir postgres $DatabaseUrl up
    }
    "down" {
        goose -dir $migrationsDir postgres $DatabaseUrl down
    }
    "down-to-zero" {
        goose -dir $migrationsDir postgres $DatabaseUrl down-to 0
    }
    "status" {
        goose -dir $migrationsDir postgres $DatabaseUrl status
    }
    "roundtrip" {
        Write-Host "Running migration validation + up + status + down-to 0 + up..."
        goose -dir $migrationsDir validate
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        goose -dir $migrationsDir postgres $DatabaseUrl up
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        goose -dir $migrationsDir postgres $DatabaseUrl status
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        goose -dir $migrationsDir postgres $DatabaseUrl down-to 0
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        goose -dir $migrationsDir postgres $DatabaseUrl up
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
}
exit $LASTEXITCODE
