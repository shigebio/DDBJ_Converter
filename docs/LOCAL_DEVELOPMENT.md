# ローカルでの起動・確認

再現性を優先する場合は、このリポジトリのDocker Compose設定を使ってください。以前の手作業で準備したコンテナには依存しません。直接起動も可能です。

| 方法 | 固定するもの | 前提 |
| --- | --- | --- |
| Docker Compose | Ruby・Linuxのイメージdigest、Bundler 2.5.22、Gemfile.lockのgem | Docker EngineとCompose v2。検証対象はx86_64 Linux |
| Windowsへ直接導入 | Ruby 3.3.13、Bundler 2.5.22、Gemfile.lockのgem | Ruby+Devkit x64。Windowsネイティブ実行は未検証 |
| Linux / WSLへ直接導入 | 同上 | Ruby 3.3.13とgemのビルド環境。OS側のライブラリ差は残る |

Rubyの版は.ruby-version、Rails 8.1.4とgemの版はGemfile.lockに記録しています。bootstrapはRubyの版を確認し、lockfileの変更を禁止して依存関係を準備します。Node.js、Python、Redis、別プロセスのDBサーバーは不要です。SQLiteはローカルファイルを使います。

## Docker Compose（このPCでの手順）

PowerShellから次を実行し、起動したターミナルを開いたままにします。

~~~powershell
wsl -e bash -lc 'cd /mnt/c/Users/nosuk/Documents/temp_tools/DDBJ_Converter && docker compose up --build'
~~~

ブラウザーで http://127.0.0.1:3000 を開いてください。初回はイメージとgemの取得に時間がかかります。通常の再起動も同じコマンドで構いません。Gemfile.lockに変更がなければビルドキャッシュを利用します。終了は起動したターミナルでCtrl+Cです。

Docker DesktopのdockerコマンドがPowerShellから利用できる環境では、リポジトリへ移動して直接実行できます。

~~~powershell
cd C:\Users\nosuk\Documents\temp_tools\DDBJ_Converter
docker compose up --build
~~~

Linux / WSLのターミナルからは、リポジトリのディレクトリで同じdocker compose up --buildを実行します。

コンテナ内の待受けは転送のため0.0.0.0ですが、ホストのポート公開は127.0.0.1:3000に限定しています。従来の確認用ポート3107とは別です。3000番が使用中の場合は、既存の利用者・プロセスを確認してから停止するか、compose.yamlのホスト側ポートだけを変更してください。

アップロードCSV・生成物はリポジトリ内のtmp/ddbj_mss_imports、SQLiteはstorage、ログはlogに保存されます。コンテナを止めても残ります。依存gemはイメージに入ります。ビルドへ渡すファイルは.dockerignoreで限定し、CSVや秘密鍵はイメージへ含めません。コードは起動時にリポジトリからマウントします。

## Windowsに直接導入する場合

1. [RubyInstaller公式ページ](https://rubyinstaller.org/downloads/)からRuby+Devkit 3.3.13-1（x64）を導入します。RubyをPATHへ追加し、Devkitの準備も完了させます。
2. 新しくPowerShellを開き、次を実行します。

~~~powershell
cd C:\Users\nosuk\Documents\temp_tools\DDBJ_Converter
ruby -v
.\bootstrap.ps1
bundle exec rails server -b 127.0.0.1
~~~

http://127.0.0.1:3000 を開きます。終了はCtrl+Cです。2回目以降は最後の起動コマンドだけで構いません。Gemfile.lockを更新した場合はbootstrapを再実行してください。

bootstrapがRubyの版の違いを報告した場合は、Ruby 3.3.13を使うターミナルへ切り替えます。gemはvendor/bundleへ、Bundlerのプロジェクト設定は.bundleへ保存します。仮想マシンやPythonのvenvは不要ですが、Ruby本体とネイティブgemのビルド環境は必要です。

このPCのWindows側にはRubyがまだ見つからないため、ここでの手順は未実行です。Dockerの検証結果と区別してください。[Rails公式導入ガイド](https://guides.rubyonrails.org/install_ruby_on_rails.html)はWindowsではWSLを案内しています。

## Linux / WSLに直接導入する場合

Ruby 3.3.13、コンパイラなどのビルドツール、必要に応じてSQLite開発ライブラリを準備してから実行します。ディストリビューション標準の古いRubyではbootstrapが停止します。

~~~bash
bash bootstrap.sh
bundle exec rails server -b 127.0.0.1
~~~

## 画面での確認

1. examples/example.csvを読み込みます。これは架空の試料データです。
2. CSVの1行目が各「CSV列」のプルダウンに反映されていることを確認します。日本語や任意の列名もそのまま選べます。列名をDDBJの項目名へ書き換える必要はありません。
3. 行ごとの値を使う項目は取得方法を「CSV列」にし、列を選択します。「固定値」のテキスト欄には全行で共通の値だけを入力します。
4. 任意項目は必要なものだけ有効にします。Featureを必要な数だけ追加し、Location・Qualifierを対応付け、登録者情報・文献情報を入力します。列名の候補が初期選択されていても対応付けを確認してください。Featureの動作例はexamples/features.csvと[FEATURE_MAPPING.md](FEATURE_MAPPING.md)を参照してください。
5. 入力欄にマウスを置くか「入力例・注意点」を開き、説明を確認します。
6. 検証・生成し、annotation.ann、sequences.fasta、manifest.tsvを保存します。エラーは修正後に再生成します。

## 自動テスト

Dockerでサーバー起動中に、別のWSLターミナルでリポジトリへ移動して実行します。

~~~bash
docker compose exec web bundle exec rails test
docker compose exec web bundle exec rails zeitwerk:check
docker compose ps
~~~

このPCのPowerShellから実行する場合は、起動コマンドと同様にwsl -e bash -lcで包みます。直接導入した場合はdocker compose exec webを外してください。

Railsテストの成功はDDBJ公式検証の成功ではありません。検証記録は[VALIDATION.md](VALIDATION.md)を参照してください。
