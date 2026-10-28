$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    # Railsアプリは生成済み。依存関係とSQLiteを準備する。
    & bundle check
    if ($LASTEXITCODE -ne 0) {
        & bundle install
        if ($LASTEXITCODE -ne 0) { throw 'bundle install に失敗しました' }
    }
    & bundle exec rails db:prepare
    if ($LASTEXITCODE -ne 0) { throw 'データベースの準備に失敗しました' }
    Write-Host '準備完了: bundle exec rails server -b 127.0.0.1'
} finally {
    Pop-Location
}
