$ErrorActionPreference = "Stop"

Set-Location "C:\JJTradingEA"
$Python = "C:\JJTradingEA\.venv\Scripts\python.exe"

if (-not (Test-Path $Python)) {
    throw "Python virtual environment is not installed."
}

& $Python -m python.main --health-check
if ($LASTEXITCODE -ne 0) {
    throw "JJ Trading EA health check failed."
}
