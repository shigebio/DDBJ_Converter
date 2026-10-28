#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
# Railsアプリは生成済み。依存関係とSQLiteを準備する。
bundle check || bundle install
bundle exec rails db:prepare
echo "準備完了: bundle exec rails server -b 127.0.0.1"
