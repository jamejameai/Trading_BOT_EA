$ErrorActionPreference = "Stop"

$InstallRoot = "C:\JJTradingEA"
$VenvPath = Join-Path $InstallRoot ".venv"

Write-Host "JJ Trading EA deployment is dry-run and live-trading disabled."

if (-not (Test-Path $InstallRoot)) {
    throw "Deployment root does not exist: $InstallRoot"
}

if (-not (Get-Command py -ErrorAction SilentlyContinue)) {
    throw "Python launcher 'py' was not found."
}

py -3.11 -m venv $VenvPath
& (Join-Path $VenvPath "Scripts\python.exe") -m pip install --upgrade pip

Write-Host "Install dependencies separately after reviewing requirements.txt."
Write-Host "Live trading remains disabled."
