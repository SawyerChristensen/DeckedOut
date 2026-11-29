#!/usr/bin/env bash
# Convenience wrapper for upload_screenshots.py (the App Store screenshots, through the Asset Library).
#
# Runs it with the project-local virtualenv (the same .venv as run.sh), forwarding all arguments.
#
# Examples:
#   ./run_screenshots.sh --version 3.7.0 --dry-run                       # show the plan
#   ./run_screenshots.sh --version 3.7.0 --sets ipad duo                 # iPad + iPhone Duo, every language
#   ./run_screenshots.sh --version 3.7.0 --sets iphone --locales ar-SA   # one language's iPhone slides
set -euo pipefail
cd "$(dirname "$0")"

if [ ! -x .venv/bin/python ]; then
    echo "Setting up virtualenv (first run)..."
    python3 -m venv .venv
    .venv/bin/pip install --quiet --upgrade pip
fi
.venv/bin/pip install --quiet -r requirements.txt

exec .venv/bin/python upload_screenshots.py "$@"
