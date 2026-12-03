param(
    [string]$Python = 'python',
    [string]$Model = 'gpt-4o-mini',
    [string]$DatabaseUrl = $env:DATABASE_URL,
    [switch]$InstallDependencies
)

$ErrorActionPreference = 'Stop'
$workspace = $PSScriptRoot
$backend = Join-Path $workspace 'backend'
$venvPython = Join-Path $backend '.venv\Scripts\python.exe'
$venvUvicorn = Join-Path $backend '.venv\Scripts\uvicorn.exe'

# Read Neon connection values from the ignored local env file without printing them.
$localEnvPath = Join-Path $workspace '.env.local'
if (Test-Path -LiteralPath $localEnvPath) {
    foreach ($line in Get-Content -LiteralPath $localEnvPath) {
        if ($line -match '^\s*(DATABASE_URL(?:_UNPOOLED)?)\s*=\s*(.*?)\s*$') {
            $name = $matches[1]
            $value = $matches[2].Trim().Trim('"').Trim("'")
            if ($name -eq 'DATABASE_URL') {
                if (-not $DatabaseUrl) { $DatabaseUrl = $value }
            } elseif (-not $env:DATABASE_URL_UNPOOLED) {
                $env:DATABASE_URL_UNPOOLED = $value
            }
        }
    }
}

if (-not (Get-Command $Python -ErrorAction SilentlyContinue)) {
    throw "Python was not found. Install Python 3.11+ or pass -Python with its full executable path."
}

try {
    & $Python --version *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Python did not start.' }
} catch {
    throw "The Python command is present but not runnable. Install Python 3.11+ from python.org, then reopen PowerShell."
}

if (-not (Test-Path $venvPython)) {
    & $Python -m venv (Join-Path $backend '.venv')
    if ($LASTEXITCODE -ne 0) { throw 'Could not create backend virtual environment.' }
}

if ($InstallDependencies -or -not (Test-Path $venvUvicorn)) {
    & $venvPython -m pip install -r (Join-Path $backend 'requirements.txt')
    if ($LASTEXITCODE -ne 0) { throw 'Could not install backend dependencies.' }
}

if (-not $env:OPENAI_MODEL) { $env:OPENAI_MODEL = $Model }
if ($DatabaseUrl) { $env:DATABASE_URL = $DatabaseUrl }
if (-not $env:TASK_FORCE_CORS_ORIGINS) {
    $env:TASK_FORCE_CORS_ORIGINS = 'http://localhost:5500,http://127.0.0.1:5500,http://localhost:8000,http://127.0.0.1:8000,http://localhost:8080,http://127.0.0.1:8080'
}

Write-Host 'Starting Task Force API on http://127.0.0.1:8000'
Write-Host 'Starting prototype website on http://127.0.0.1:5500'
if (-not $env:OPENAI_API_KEY) { Write-Host 'No OPENAI_API_KEY set: breakdown uses the local fallback.' }
if (-not $env:DATABASE_URL) { Write-Host 'No DATABASE_URL set: PostgreSQL accounts and cloud task sync are unavailable.' }

$api = Start-Process -FilePath $venvUvicorn -ArgumentList @('app:app','--host','127.0.0.1','--port','8000') -WorkingDirectory $backend -PassThru -WindowStyle Hidden
$web = $null
try {
    $ready = $false
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        try {
            $health = Invoke-RestMethod -Uri 'http://127.0.0.1:8000/health' -TimeoutSec 2
            $ready = $true
            break
        } catch { Start-Sleep -Milliseconds 500 }
    }
    if (-not $ready) { throw 'The API did not become ready. Check that port 8000 is available.' }
    $web = Start-Process -FilePath $venvPython -ArgumentList @('-m','http.server','5500','--bind','127.0.0.1','--directory',$workspace) -WindowStyle Hidden -PassThru
    Start-Sleep -Milliseconds 400
    if ($web.HasExited) { throw 'The website server did not start. Check that port 5500 is available.' }
    Start-Process 'http://127.0.0.1:5500/home-page.html'
    Write-Host "API status: $($health.ai)"
    Write-Host 'In Settings > AI and automations, choose Check connection and set the backend base URL to http://127.0.0.1:8000 if it is not already set.'
    Write-Host "Stop the local servers with: Stop-Process -Id $($api.Id),$($web.Id)"
} catch {
    Stop-Process -Id $api.Id -ErrorAction SilentlyContinue
    if ($web) { Stop-Process -Id $web.Id -ErrorAction SilentlyContinue }
    throw
}

