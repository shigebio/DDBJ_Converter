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

# 入力規則・列選択・再現用環境の検証

検証日: 2026-10-29（日本時間）。

## 実行結果

| 確認 | 結果 |
| --- | --- |
| 固定digestのRubyからDockerfile.localをビルド | 成功。既存の手動準備コンテナのgemを再利用せず、Gemfile.lockから74 gemsを導入 |
| Docker Compose起動・ヘルスチェック | healthy、ホスト公開は127.0.0.1:3000 |
| Compose内のbundle exec rails test | 49 tests / 981 assertions、失敗・エラー・skipなし |
| Compose内のbundle exec rails zeitwerk:check | All is good |
| Windows側からトップページへHTTP接続 | HTTP 200 |
| 実HTTPでの架空データによる確認 | CSRF付きCSV受付、プレビュー、101配列の生成、3ファイル保存、順序とダイジェスト、静的アセット取得に成功 |
| bootstrap.ps1 / bootstrap.sh | PowerShell構文解析とbash -nに成功。WindowsへのRuby導入・ネイティブ起動は未実施 |
| git diff --check | 成功 |

追加のテストでは、ISO採取日・未来日・欠測理由、国名と緯度経度、統制値、氏名、公開予定日、新種提唱予定、CSV列数、出力の位置とID整合性を確認しています。入力例のtitle属性と展開可能な説明の対応も検査しています。

日本語・記号・カンマを含むCSVヘッダーが各プルダウンの表示と値にそのまま反映され、手動で選んだ列から変換できることを結合テストで確認しました。別CSVの読み込み後に候補が更新されることも確認しています。

提供された参考ANN/FASTAはローカルで構造を調べ、実データをテストやリポジトリへコピーしていません。461エントリの回帰テストも架空の内容です。

## 残る検証

- DDBJ公式Validator / UMEによる検証。
- WindowsネイティブRubyでのセットアップと起動。
- 実ブラウザーでの表示・ホバー操作の確認。前回の画面操作ツールはWindowsのブラウザーURLを判定できず停止しました。HTTP・HTML検証と実画面の確認は区別しています。

再現手順は[LOCAL_DEVELOPMENT.md](LOCAL_DEVELOPMENT.md)を参照してください。

# Feature対応付けへの変更

検証日: 2026-10-29（日本時間）。

- Rails全体: 64 tests / 1081 assertions、失敗・エラー・skipなし。
- zeitwerk:check: All is good。
- 実HTTP: 101配列のCSV受付・生成・3ファイル保存、行ごとに異なるcodon_startの保持に成功。
- 実HTTP: 画面のフォーム内CSRFトークンで、別送信先のFeature用CSV保存にも成功。
- DOMテスト（jsdom 26.1.0 / Stimulus 3.2.2、検証時のみ使用）: 42種類の追加、同一CDSの複数追加、削除、固有のフォーム名・ID、列名候補の選択、フォーム送信データを確認。実ブラウザーでの見た目の検証とは区別する。
- Windowsから127.0.0.1:3000: HTTP 200。
- git diff --check: 成功。

単体・結合テストには、CDS/rRNA/exonの混在、複数exonの順序、空のLocationによるFeature省略、codon_startを検証・補正せず出力すること、タブ等による列破損の防止、必須項目と存在しない列、値なしQualifier、既存セルを保持する空列追加を含む。

本変更で「生物学的検証が完了するまでCDSを禁止する」旧方針を廃止した。codon_start・読み枠・翻訳・遺伝暗号・終止コドン・Locationの妥当性検証は、今後の実装予定にも含めない。上記テストは変換結果の保持とアプリ動作の確認であり、DDBJ公式の受理確認ではない。

# エラー後の入力保持

検証日: 2026-10-30（日本時間）。

- Rails全体: 68 tests / 1272 assertions、失敗・エラー・skipなし。
- zeitwerk:check: All is good。
- 戻るリンクで列選択・固定値・登録者・文献・公開日・新種予定・複数Featureを復元し、修正して再送信できることを確認。
- 空欄・チェック解除・Feature削除を保持し、新CSV・別セッションと設定を分離することを確認。
- Feature用CSV保存のエラー後の復元、長い入力、HTMLエスケープ、保存JSONのダウンロード拒否を確認。
- 入力内容はCookieへ格納せず、CSVと同じローカル作業ディレクトリへ保存する。


## 2026-10-30: スラッシュ日付とANN項目の保持

- collection_dateのYYYY/M/Dを、年月日が実在する場合のみYYYY-MM-DDへ整形。入力CSVは変更せず、行番号付きで変換を通知。
- 年のみ・年月のみ・ISO期間・UTC日時・欠測理由は保持。不正日付、曖昧な月日順、Excelシリアル値、未来日は拒否。
- sourceのff_definitionとSUBMITTERのphoneを任意項目として入力・保存・出力。未選択・空欄は出力しない。
- 既存DockerイメージでRails全テスト: 72 runs, 1468 assertions, 0 failures, 0 errors, 0 skips。zeitwerk:checkも成功。
- ユーザー提供の461行CSVをローカルで変換し成功。テスト用に全配列がAなのでsourceは全件1..1。
- メモリ上だけで同じIDの提供FASTA配列を使用し、元ANNと照合。全461件のID順序、source範囲、Feature、Qualifier値、COMMON情報、FASTA配列が一致。比較ではQualifierの並び順と元ANNのQualifier名末尾空白を除外。バイト単位の同一性を主張するものではない。
- 残る通知は日付整形、同一配列、未同定種名。実データはリポジトリへ保存せず、外部送信もしていない。
- DDBJ公式Validator / UMEは未実行。codon_startやLocationなどの生物学的妥当性は検査対象外。
