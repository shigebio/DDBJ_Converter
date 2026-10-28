#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
TARGET=ddbj_mss_builder
if [[ "$#" -gt 0 ]]; then TARGET="$1"; fi
if [[ -e "$TARGET" ]]; then echo "Refusing to overwrite $TARGET" >&2; exit 1; fi
rails _8.1.4_ new "$TARGET" --database=sqlite3 --skip-git
cp -R "$ROOT/rails_overlay/." "$TARGET/"
echo "Rails generated: $TARGET"
