$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    if (-not (Get-Command ruby -ErrorAction SilentlyContinue)) {
        throw 'Rubyが見つかりません。docs/LOCAL_DEVELOPMENT.mdを参照してRuby+Devkitを導入してください。'
    }
    $expectedRuby = (Get-Content -LiteralPath '.ruby-version' -Raw).Trim() -replace '^ruby-', ''
    $actualRuby = (& ruby -e 'print RUBY_VERSION')
    if ($LASTEXITCODE -ne 0 -or $actualRuby -ne $expectedRuby) {
        throw "再現用のRubyは$expectedRubyです。現在: $actualRuby"
    }
    $lockText = Get-Content -LiteralPath 'Gemfile.lock' -Raw
    $bundlerVersion = [regex]::Match($lockText, '(?m)^BUNDLED WITH\r?\n\s+(\S+)').Groups[1].Value
    if (-not $bundlerVersion) { throw 'Gemfile.lockにBundlerの版がありません' }
    & gem list --installed bundler --version $bundlerVersion
    if ($LASTEXITCODE -ne 0) {
        & gem install bundler --version $bundlerVersion --no-document
        if ($LASTEXITCODE -ne 0) { throw 'Bundlerのインストールに失敗しました' }
    }
    # gemをこのプロジェクト内へ保存し、lockfileを変更せず準備する。
    $bundleSelector = '_' + $bundlerVersion + '_'
    & bundle $bundleSelector config set --local path vendor/bundle
    if ($LASTEXITCODE -ne 0) { throw 'gemの保存先設定に失敗しました' }
    & bundle $bundleSelector config set --local frozen true
    if ($LASTEXITCODE -ne 0) { throw '依存関係の固定に失敗しました' }
    & bundle $bundleSelector check
    if ($LASTEXITCODE -ne 0) {
        & bundle $bundleSelector install
        if ($LASTEXITCODE -ne 0) { throw 'bundle install に失敗しました' }
    }
    & bundle $bundleSelector exec rails db:prepare
    if ($LASTEXITCODE -ne 0) { throw 'データベースの準備に失敗しました' }
    Write-Host '準備完了: bundle exec rails server -b 127.0.0.1'
} finally {
    Pop-Location
}
