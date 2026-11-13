# DDBJ_Converter

Sanger法で得たDNA配列と試料メタデータのUTF-8 CSVを、DDBJ Mass Submission System（MSS）向けのファイルへ変換する、ローカル専用のRails GUIです。100件を超える配列を扱い、入力の1行を1エントリとして順序を保持します。

リポジトリ直下のRailsアプリへ移行済みです。Railsのテストとローカル起動を確認しています。出力は登録用の草案であり、**DDBJ公式Validator / UMEによる検証は未実施です**。

## 必要な環境

- 直接起動: Ruby 3.3.13（.ruby-version）、Rails 8.1.4（Gemfile.lock）
- Docker起動: Docker EngineとCompose v2。ホストへのRuby導入は不要
- Bundler、SQLite3を利用できる環境
- WindowsではRubyInstaller + Devkitなど、gemのインストールに必要な開発環境

依存関係はGemfile.lockで固定しています。Windows向けの依存関係もlockfileに含みますが、Windowsネイティブでの起動は未検証です。検証はWSL上のDocker内で行いました。

## 起動

再現性を優先する場合は、リポジトリのディレクトリで次を実行します。

~~~bash
docker compose up --build
~~~

http://127.0.0.1:3000 を開いてください。終了はCtrl+Cです。Ruby・OSのイメージをdigestで固定し、Bundlerとgemも指定した版を使います。以前の手作業で準備したコンテナは不要です。コードはローカルの作業コピーを使用します。

WindowsにRuby+Devkit 3.3.13を直接導入して使う場合:

~~~powershell
.\bootstrap.ps1
bundle exec rails server -b 127.0.0.1
~~~

Linux / macOS / WSLにRuby 3.3.13を導入して使う場合:

~~~bash
bash bootstrap.sh
bundle exec rails server -b 127.0.0.1
~~~

bootstrapはRubyの版を確認し、Bundlerをlockfileの版にそろえ、gemをvendor/bundleへ保存してSQLiteを準備します。仮想環境は必須ではありません。lockfileを更新せずに依存関係を導入します。

このPCでのPowerShellからのWSL起動コマンド、初回導入、停止、画面の確認手順は [docs/LOCAL_DEVELOPMENT.md](docs/LOCAL_DEVELOPMENT.md) を参照してください。

## 使い方

1. ヘッダー付きUTF-8 CSVを読み込みます。上限は20 MBです。→[テンプレート](https://github.com/shigebio/DDBJ_Converter/blob/main/template.csv)
2. CSVの1行目から列名を自動認識し、プルダウンに追加します。プレビューを確認し、エントリIDと配列の列を選びます。列名の手入力やDDBJ項目名への変更は不要です。日本語の列名も選べます。
3. source QualifierにCSV列または固定値を対応付けます。任意項目は明示的にチェックした場合だけ出力します。
4. 必要なFeatureを追加し、LocationとQualifierをCSV列へ対応付けます。同じFeatureも複数追加できます。SUBMITTER / REFERENCE、必要な場合は公開保留日を入力します。
5. 「対応付けてMSSファイルを生成」を押すと、同じ画面に検証結果を表示します。エラー一覧から該当欄へ移動でき、欄の近くにも説明を表示します。CSVの値のエラーは行番号・entry_id・項目・入力値を確認して元CSVを修正してください。成功時は同じ画面からANNとFASTAを保存できます。

非同期送信では入力欄・追加したFeature・開閉状態を保持します。通信失敗時も入力を残し、送信中の二重操作を防ぎます。検証中または生成後に入力を編集すると、古い結果のダウンロード案内を消して再検証を促します。Feature用CSVも同じ画面から保存できます。JavaScriptが無効の場合は、入力を復元したフォームを再表示します。新しいCSVを読み込むと設定は初期化します。

| 出力 | 内容 |
| --- | --- |
| annotation.ann | ヘッダーなしの5列タブ区切りアノテーション |
| sequences.fasta | 各エントリ末尾に // を持つMSS用配列 |

入力順序を維持し、同じ配列でも別IDなら削除・統合しません。同一配列は警告、重複IDはエラーです。塩基配列は大文字へ変換しますが、塩基の順序・種類は変更しません。エラー時には部分出力せず、再生成の検証に失敗した場合は前回の出力もダウンロードできなくなります。

CDS、rRNA、exonなど、DDBJ推奨対応表の42種類のFeatureを選べます。FeatureのLocationセルが空欄の行には、そのFeatureを付けません。Qualifierの値はCSVからそのまま出力し、空欄は省略します（対応表の必須項目を除く）。追加しなければsourceのみを出力します。

このアプリは変換ツールです。codon_startの値・読み枠・翻訳・遺伝暗号・終止コドン・Locationの生物学的な妥当性は検証も推定もしません。実装予定もありません。入力された値を変換結果へ保持することを役割とします。

CSVに必要な列がない場合は、Featureと使うQualifierを選び、「Feature用の空列を追加したCSVを保存」を押してください。元の値を保持してCDS_1_location、CDS_1_codon_startなどの空列を追加します。値を記入して読み込み直し、Featureを追加して対応付けます。架空の入力例は[examples/features.csv](examples/features.csv)、詳しい手順は[docs/FEATURE_MAPPING.md](docs/FEATURE_MAPPING.md)を参照してください。

## 入力例と検証

入力欄にマウスを置くと入力例や注意点を表示します。同じ説明は「入力例・注意点」を開いても読めます。

採取日のYYYY/M/D形式（例 2024/9/18）は、実在日を確認してYYYY-MM-DDへ整形し、結果画面で変換内容を知らせます。元CSVは変更しません。ISO形式の年・年月・期間・UTC日時はそのまま保持します。

採取日のISO形式・実在日・未来日、採取地の国名、緯度経度、mol_type・organelle、氏名の形式などを検証します。Excelのシリアル値や不正な値を推測で修正することはありません。CSV行の列数不一致や空行もエラーになります。

- sourceのff_definitionとSUBMITTERの電話番号（phone）も任意入力できます。ff_definitionは選択した場合のみ、電話番号は入力がある場合のみ出力します。
- ab_nameは「Example,T.」の形式で、カンマの直後に空白を入れません。複数名はセミコロンで区切ります。
- sourceの採取地はgeo_loc_nameです。CSVのcountry列を使う場合は明示的に対応付けます。SUBMITTERのcountryは引き続き使います。
- 公開保留日はYYYYMMDDです。空欄は公開保留日なし（即時公開の扱い）です。過去日と、登録時に指摘のあった12月29日〜1月3日を拒否します。
- 生物名が「Genus sp.」の場合、新種提唱の有無を選びます。新種提唱の場合は識別子が必要です。
- source_organism、source_organelleなどのsource_付き列名も自動認識します。organelleの固定値は規定値の候補から選べます。核ゲノム由来は使用チェックを外すか「出力しない」を選び、混在CSVでは該当行を空欄にします。空欄の行も配列自体は出力します。
- 核・ミトコンドリアの由来を自動判定しません。organelle、transl_table、codon_startは利用者が用意した値を対応付けます。

規則の根拠、BioSampleとMSSの適用範囲、未対応項目は [docs/VALIDATION_RULES.md](docs/VALIDATION_RULES.md) を参照してください。公式Validatorによる検証は別途必要です。

## ローカル保存と取扱い

CSV・生成ファイル・送信したフォーム内容は tmp/ddbj_mss_imports/ のセッション別サブディレクトリに保存します。自動削除は未実装です。作業終了後、サーバーを停止して不要な作業ディレクトリを削除してください。別セッションからは元の作業データにアクセスできません。

アプリからDDBJへの登録や試料データの外部送信は行いません。依存関係のインストールにはネット接続が必要です。未公開配列、実際の試料情報・連絡先をGitへ追加しないでください。examples/example.csvとテストデータは架空の検証用データです。

## テスト

~~~bash
bundle exec ruby test/lib/builder_test.rb
bundle exec rails test
bundle exec rails zeitwerk:check
~~~

Railsテストは一時ディレクトリを分離して実行します。変換処理に加えて、101配列の出力順序、ANN・FASTAの保存、無効な入力、HTMLエスケープ、セッション分離、失敗した再生成の処理を検証します。

画面側のDOMテスト（開発時のみNode.js 22が必要。アプリ起動には不要）:

~~~bash
cd test/javascript
npm ci --ignore-scripts
npm test
~~~

検証記録は [docs/VALIDATION.md](docs/VALIDATION.md)、設計は [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)、今後の作業は [docs/ROADMAP.md](docs/ROADMAP.md) を参照してください。

## 公式資料

- https://www.ddbj.nig.ac.jp/ddbj/mss.html
- https://www.ddbj.nig.ac.jp/ddbj/file-format.html
- https://www.ddbj.nig.ac.jp/ddbj/qualifiers.html
- https://www.insdc.org/submitting-standards/feature-table/
