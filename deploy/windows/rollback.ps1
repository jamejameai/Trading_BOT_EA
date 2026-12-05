$ErrorActionPreference = "Stop"

Write-Host "Emergency rollback: stop new entries and preserve existing protective management."
Write-Host "Review running processes and the MT5 EA input before terminating anything."

# This script intentionally performs no broker operation.
Get-Process -Name python -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -like "C:\JJTradingEA*" } |
    Format-Table Id, ProcessName, Path
