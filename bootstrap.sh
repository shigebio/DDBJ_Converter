#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if ! command -v ruby >/dev/null; then
  echo 'Rubyが見つかりません。docs/LOCAL_DEVELOPMENT.mdを参照してください。' >&2
  exit 1
fi
expected_ruby="$(tr -d '\r\n' < .ruby-version | sed 's/^ruby-//')"
actual_ruby="$(ruby -e 'print RUBY_VERSION')"
if [[ "$actual_ruby" != "$expected_ruby" ]]; then
  echo "再現用のRubyは$expected_rubyです。現在: $actual_ruby" >&2
  exit 1
fi
bundler_version="$(ruby -e 'print File.read("Gemfile.lock")[/BUNDLED WITH\s+(\S+)/, 1]')"
[[ -n "$bundler_version" ]] || { echo 'Bundlerの版がありません' >&2; exit 1; }
gem list --installed bundler --version "$bundler_version" || gem install bundler --version "$bundler_version" --no-document
# gemをこのプロジェクト内へ保存し、lockfileを変更せず準備する。
bundle_selector="$(printf '_%s_' "$bundler_version")"
bundle "$bundle_selector" config set --local path vendor/bundle
bundle "$bundle_selector" config set --local frozen true
bundle "$bundle_selector" check || bundle "$bundle_selector" install
bundle "$bundle_selector" exec rails db:prepare
echo '準備完了: bundle exec rails server -b 127.0.0.1'
