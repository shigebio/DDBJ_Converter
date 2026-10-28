# Stage 0 検証記録

検証日: 2026-10-28（日本時間）。

## 環境

Windows上の作業コピーをWSLのDockerへマウントして実行しました。

- Dockerイメージ: ruby:3.3-bookworm
- イメージdigest: sha256:83e8c7a6c1eec6af3015a812c64bc23705d59cdec97ed16f09f83d0971f6c50d
- Ruby 3.3.13、Rails 8.1.4、Puma 8.0.2
- SQLiteと依存gemのバージョンはGemfile.lockを参照。

## アプリ生成

既存のREADMEを保持し、リポジトリ直下で実行しました。フレームワークのファイルを手書きで代用していません。

~~~bash
rails _8.1.4_ new . --name=ddbj_converter --database=sqlite3 \
  --skip-git --skip --no-rc --skip-bundle --skip-kamal --skip-docker \
  --skip-solid --skip-thruster --skip-action-mailer --skip-action-mailbox \
  --skip-action-text --skip-active-storage --skip-action-cable --skip-active-job \
  --skip-system-test --skip-ci --skip-rubocop --skip-brakeman \
  --skip-bundler-audit --skip-bootsnap --skip-dev-gems --skip-jbuilder
~~~

overlay移行後、依存gemをインストールし、rails importmap:install turbo:install stimulus:installを実行しました。アプリが送信・キュー処理を必要としないため、メールやバックグラウンドジョブなどは生成対象から外しています。

## 実行結果

| 確認 | 結果 |
| --- | --- |
| 移行前の単体テスト | 6 tests / 23 assertions、失敗なし |
| bundle exec ruby test/lib/builder_test.rb | 6 tests / 23 assertions、失敗なし |
| bundle exec rails test | 17 tests / 118 assertions、失敗・エラー・skipなし |
| bundle exec rails zeitwerk:check | All is good |
| bundle exec rails db:prepare | 成功 |
| 開発サーバー起動 | Puma起動、127.0.0.1:3107でHTTP 200 |
| 実際のHTTPリクエスト | CSRFトークン付きCSV受付 → プレビュー → 101配列生成 → 3ファイル保存に成功 |
| 静的アセット | トップページ参照のCSS・JavaScript等がHTTP 200 |
| 一時ファイル・秘密鍵を除いたソースでの再確認 | bootstrapと全17テストが成功 |
| bootstrap | bash版の実行とPowerShell版の構文解析に成功 |

HTTP確認はCookieを保持するローカルクライアントから行い、配列の大文字化と順序、101エントリ、5列構造、manifestの行番号・配列長・SHA-256を検証しました。入力・氏名・連絡先は架空データです。

結合テストには、無効CSV・文字コード・サイズ超過、HTMLエスケープ、別セッションからのアクセス防止、出力の許可リスト、エラー時の部分出力防止、失敗した再生成による前回出力の無効化も含みます。

## 未検証

- DDBJ公式Validator / UMEによる受理確認。上記の成功は基本形式・アプリ動作の検証です。
- WindowsネイティブRuby環境での起動。
- 実ブラウザーによる操作・表示の自動テスト。
- 公開ホスティングおよびproductionモードの運用。

DDBJへ提出可能であるとは判定していません。
