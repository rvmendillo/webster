#!/usr/bin/env bash
# Unpacks the word database and makes Lacuna.xcodeproj from project.yml.
#
#   ios/bootstrap.sh               macOS: both
#   ios/bootstrap.sh --no-project  Linux or macOS: only the word database, for the tests of LacunaKit
set -euo pipefail
cd "$(dirname "$0")"

packed=../data/lexicon.sqlite.xz
words=Lacuna/Resources/lexicon.sqlite
if [ ! -f "$words" ] || [ "$packed" -nt "$words" ]; then
  mkdir -p "$(dirname "$words")"
  # Python reads xz everywhere; macOS has no xz command of its own.
  python3 - "$packed" "$words.part" <<'PY'
import lzma, shutil, sys
with lzma.open(sys.argv[1]) as packed, open(sys.argv[2], "wb") as out:
    shutil.copyfileobj(packed, out, 1 << 20)
PY
  mv "$words.part" "$words"
  echo "Unpacked the word database."
fi

[ "${1:-}" = "--no-project" ] && exit 0
if ! command -v xcodegen > /dev/null; then
  echo "XcodeGen is needed: brew install xcodegen" >&2
  exit 1
fi
xcodegen generate --quiet
echo "Open ios/Lacuna.xcodeproj."
