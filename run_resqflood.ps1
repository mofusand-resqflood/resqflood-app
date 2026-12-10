
$envFile = Join-Path $PSScriptRoot ".env.json"

if (-not (Test-Path $envFile)) {
    throw ".env.json not found!"
}

$config = Get-Content $envFile -Raw | ConvertFrom-Json

$url = $config.SUPABASE_URL
$key = $config.SUPABASE_ANON_KEY

if ([string]::IsNullOrWhiteSpace($url) -or
    [string]::IsNullOrWhiteSpace($key)) {
    throw "Supabase URL or key is missing!"
}

$defines = @(
    "--dart-define=SUPABASE_URL=$url",
    "--dart-define=SUPABASE_ANON_KEY=$key"
)

# RQF-331: coordinator SMS number (optional). Set COORDINATOR_SMS_NUMBER
# in .env.json, for example "+60123456789". Never commit .env.json.
$coordinatorNumber = $config.COORDINATOR_SMS_NUMBER

if ([string]::IsNullOrWhiteSpace($coordinatorNumber)) {
    Write-Warning "COORDINATOR_SMS_NUMBER is not set in .env.json. The Emergency SMS update screen will not open the SMS app."
} else {
    $defines += "--dart-define=COORDINATOR_SMS_NUMBER=$coordinatorNumber"
}

flutter run @defines