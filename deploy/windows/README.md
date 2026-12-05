# Windows VPS Deployment

This is a documentation and deployment-control scaffold only. It does not start
trading, copy credentials, or enable live order submission.

## Required host components

- Windows Server or desktop VPS
- Installed MetaTrader 5 Desktop
- Verified MT5 demo account
- Python 3.11 or newer
- Loopback-only bridge binding
- Windows Task Scheduler or a supervised Windows service
- Secret storage outside the repository

## Deployment sequence

1. Copy the project to `C:\JJTradingEA`.
2. Copy `.env.example` to a protected location outside the repository.
3. Create the virtual environment.
4. Install pinned dependencies only after the Windows package requirements are verified.
5. Import the MQL5 modules and EA into MT5's Data Folder.
6. Compile with MetaEditor.
7. Run `python -m python.main --health-check` from PowerShell.
8. Attach the EA to charts only with `EnableLiveTrading=false`.
9. Verify logs, heartbeats, broker symbol discovery, and position reconciliation.
10. Stop and wait for explicit user authorization before a later live-enablement phase.

## Account handling

Log in to the Exness demo account using MT5 Desktop. The Python checker attaches to
that existing terminal session and verifies the expected server and login. It does
not receive or handle the account password.

## Demo evidence setup

Create and log into an Exness MT5 demo account in MT5 Desktop, then set the expected
account identity in the Windows process environment:

```powershell
$env:MT5_SERVER = "<verified demo server>"
$env:MT5_LOGIN = "<verified demo login>"
```

Clear the variables after use:

```powershell
Remove-Item Env:MT5_LOGIN
Remove-Item Env:MT5_SERVER
```

Run the non-trading account/symbol verification:

```powershell
py -3.11 -m pip install MetaTrader5
py -3.11 -m python.demo_setup
```

The script prints a masked login, server, account currency, account trade mode, and
broker symbol specifications. It does not handle a password or enable the EA.

Run the automated Python preflight from PowerShell:

```powershell
.\deploy\windows\test-preflight.ps1
```

The preflight does not replace MetaEditor compilation, MT5 Strategy Tester, or demo
forward testing.
