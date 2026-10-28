# DDBJ_Converter

Sanger法で得たDNA配列と試料メタデータのUTF-8 CSVを、DDBJ Mass Submission System（MSS）向けのファイルへ変換する、ローカル専用のRails GUIです。100件を超える配列を扱い、入力の1行を1エントリとして順序を保持します。

リポジトリ直下のRailsアプリへ移行済みです。Railsのテストとローカル起動を確認しています。出力は登録用の草案であり、**DDBJ公式Validator / UMEによる検証は未実施です**。

## 必要な環境

- Ruby 3.2以上（検証環境はRuby 3.3.13、Rails 8.1.4）
- Bundler、SQLite3を利用できる環境
- WindowsではRubyInstaller + Devkitなど、gemのインストールに必要な開発環境

依存関係はGemfile.lockで固定しています。Windows向けの依存関係もlockfileに含みますが、Windowsネイティブでの起動は未検証です。検証はWSL上のDocker内で行いました。

## 起動

このリポジトリのディレクトリで実行してください。以前のような別ディレクトリへのRails生成は不要です。

Windows（PowerShell）:

~~~powershell
.\bootstrap.ps1
bundle exec rails server -b 127.0.0.1
~~~

Linux / macOS / WSL:

~~~bash
bash bootstrap.sh
bundle exec rails server -b 127.0.0.1
~~~

ブラウザーで http://127.0.0.1:3000 を開きます。bootstrapは依存関係のインストールとSQLiteの準備を行います。同じディレクトリで再実行できます。サーバーはローカル接続専用です。公開ホスティング向けの設定・レビューはしていません。

## 使い方

1. ヘッダー付きUTF-8 CSVを読み込みます。上限は20 MBです。
2. プレビューを確認し、エントリIDと配列のCSV列を選びます。
3. source QualifierにCSV列または固定値を対応付けます。任意項目は明示的にチェックした場合だけ出力します。
4. rRNAのproduct・配列端の状態、共通のSUBMITTER / REFERENCE情報を確認・入力します。
5. 検証後に3種類のファイルを保存します。エラーがあれば行番号と内容を確認して修正します。

| 出力 | 内容 |
| --- | --- |
| annotation.ann | ヘッダーなしの5列タブ区切りアノテーション |
| sequences.fasta | 各エントリ末尾に // を持つMSS用配列 |
| manifest.tsv | CSV行番号、エントリID、配列長、出力配列のSHA-256 |

入力順序を維持し、同じ配列でも別IDなら削除・統合しません。同一配列は警告、重複IDはエラーです。塩基配列は大文字へ変換しますが、塩基の順序・種類は変更しません。エラー時には部分出力せず、再生成の検証に失敗した場合は前回の出力もダウンロードできなくなります。

対応FeatureはrRNAまたはFeatureなしです。CDS / cytbは未対応です。Qualifier一覧は限定的であり、公式の全規則を実装したものではありません。初期表示の列候補・固定値・rRNA設定が試料に合うか、必ず確認してください。

## ローカル保存と取扱い

CSVと生成ファイルは tmp/ddbj_mss_imports/ のセッション別サブディレクトリに保存します。自動削除は未実装です。作業終了後、サーバーを停止して不要な作業ディレクトリを削除してください。別セッションからは元の作業データにアクセスできません。

アプリからDDBJへの登録や試料データの外部送信は行いません。依存関係のインストールにはネット接続が必要です。未公開配列、実際の試料情報・連絡先をGitへ追加しないでください。examples/example.csvとテストデータは架空の検証用データです。

## テスト

~~~bash
bundle exec ruby test/lib/builder_test.rb
bundle exec rails test
bundle exec rails zeitwerk:check
~~~

Railsテストは一時ディレクトリを分離して実行します。変換処理に加えて、101配列の出力順序、3ファイルの保存、無効な入力、HTMLエスケープ、セッション分離、失敗した再生成の処理を検証します。

検証記録は [docs/VALIDATION.md](docs/VALIDATION.md)、設計は [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)、今後の作業は [docs/ROADMAP.md](docs/ROADMAP.md) を参照してください。

## 公式資料

- https://www.ddbj.nig.ac.jp/ddbj/mss.html
- https://www.ddbj.nig.ac.jp/ddbj/file-format.html
- https://www.ddbj.nig.ac.jp/ddbj/qualifiers.html
- https://www.insdc.org/submitting-standards/feature-table/
