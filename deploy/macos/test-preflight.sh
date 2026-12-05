#!/usr/bin/env bash

set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "ERROR: This preflight is intended for macOS."
    exit 1
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
VENV_PYTHON="$PROJECT_ROOT/.venv/bin/python"

if [[ -x "$VENV_PYTHON" ]]; then
    PYTHON="$VENV_PYTHON"
elif command -v python3 >/dev/null 2>&1; then
    PYTHON="$(command -v python3)"
else
    echo "ERROR: Python 3.11 or newer is required."
    exit 1
fi

if ! "$PYTHON" -c 'import sys; raise SystemExit(sys.version_info < (3, 11))'; then
    echo "ERROR: Python 3.11 or newer is required; found: $("$PYTHON" --version 2>&1)"
    exit 1
fi

cd "$PROJECT_ROOT"

echo "Running Python compile check..."
"$PYTHON" -m compileall -q python backtesting tests

echo "Running unit tests..."
"$PYTHON" -m unittest discover -s tests -v

echo "Running non-trading health check..."
"$PYTHON" -m python.main --health-check

if [[ -d "/Applications/MetaTrader 5.app" ]]; then
    echo "MT5_DESKTOP_APP=found (/Applications/MetaTrader 5.app)"
elif [[ -d "$HOME/Applications/MetaTrader 5.app" ]]; then
    echo "MT5_DESKTOP_APP=found ($HOME/Applications/MetaTrader 5.app)"
else
    echo "ERROR: MetaTrader 5 Desktop.app was not found in /Applications or ~/Applications."
    exit 1
fi

echo "Python preflight passed. This does not verify a broker connection."
echo "The Python MetaTrader5 adapter is Windows-only; MQL5 compilation and demo testing must be verified in MT5 Desktop."
echo "Keep EnableLiveTrading=false and use a demo account only."
