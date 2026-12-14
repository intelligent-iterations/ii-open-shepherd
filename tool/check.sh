#!/usr/bin/env bash
# Run from a clean Git checkout of the app.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub test -r expanded
python3 -m unittest discover -s host
