$ErrorActionPreference = "Stop"

$ProjectRoot = "C:\JJTradingEA"
$Python = Join-Path $ProjectRoot ".venv\Scripts\python.exe"

if (-not (Test-Path $Python)) {
    throw "Python virtual environment is not installed."
}

Set-Location $ProjectRoot
Write-Host "Running Python compile check..."
& $Python -m compileall -q python backtesting tests
if ($LASTEXITCODE -ne 0) {
    throw "Python compile check failed."
}

Write-Host "Running unit tests..."
& $Python -m unittest discover -s tests -v
if ($LASTEXITCODE -ne 0) {
    throw "Unit tests failed."
}

Write-Host "Running non-trading health check..."
& $Python -m python.main --health-check
if ($LASTEXITCODE -ne 0) {
    throw "Health check failed."
}

Write-Host "Python preflight passed. MQL5 must still be compiled and tested in MT5 Strategy Tester."
Write-Host "Do not attach to a live account. This script does not enable trading."
