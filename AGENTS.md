# AGENTS.md — DDBJ_Converter

## 目的

Sanger法のDNA配列とメタデータを含むUTF-8 CSVから、DDBJ Mass Submission System（MSS）向けファイルを生成する、ローカル専用のRuby on Rails GUIを開発します。100配列を超える登録を想定します。目的はCSVからANN/FASTAへの変換です。利用者が選択したCDS、rRNA、exonなどのFeatureとQualifierをそのまま展開します。codon_startの値・読み枠・翻訳・遺伝暗号・終止コドン・Locationの生物学的な検証や推定は実装せず、今後の実装予定にも含めません。これらの検証をCDS出力の条件にしないでください。

リポジトリ直下に通常のRails 8.1.4アプリがあります。旧overlayは重複を残さず移行済みです。編集前にREADME.md、docs/ARCHITECTURE.md、docs/ROADMAP.mdを読んでください。WSL/Dockerでテストとローカル起動を検証しています。正確な範囲はdocs/VALIDATION.mdを参照してください。Windowsネイティブ環境とDDBJ公式検証は未確認です。

## 科学的な正確性

- 試料メタデータ、分類群、採取地・採取日、配列、鎖方向、読み枠、アクセッション番号を捏造・推測・置換・無断修正しないでください。元CSVの行番号と項目を示してエラーを報告します。
- 入力1行につき1エントリとし、元の順序を保持します。同一塩基配列を重複排除しません。IDの重複はエラー、別IDの同一配列は警告です。
- source Qualifierと遺伝子・FeatureのQualifierを分離します。必須条件はDDBJ/INSDCの版と選択Featureに依存します。任意項目には明示的な選択が必要です。現在のカタログは全項目を網羅していません。
- 元CSV行番号、存在する場合の試料ID、エントリID、配列長、配列ダイジェストを追跡可能にします。現在の出力は塩基を大文字化しますが、順序と種類は変更しません。この挙動を文書化してテストしてください。
- MSS形式の配列と、ヘッダーなし5列タブ区切りアノテーションを生成し、IDの一致とレコード終端を確認します。提出可能と判断する前に、公式仕様と公式Validatorで検証してください。
- 基本的な形式検査とDDBJによる公式検証を区別します。検証成功を捏造しません。
- 未公開の実配列、個人情報を含む試料メタデータ、認証情報、連絡先をコミットしません。テストには架空データを使います。明示的な指示なしに非公開データを外部へ送信しません。

## 技術と安全性

- Ruby on Rails、ERB/Hotwire、SQLite、標準Ruby CSVを優先します。理由なくReactを追加しません。
- 直接起動では127.0.0.1で待ち受けます。Composeの場合のみコンテナ内の待受けを0.0.0.0にし、ホストの公開先を127.0.0.1へ限定します。公開ホスティング向けのレビューは未実施です。CSV・フォーム入力の検査、アップロード容量制限、HTMLエスケープ、一時ファイル保護、安全なパス処理を維持します。
- CSV解析、対応付け、書式検査、MSS出力は、テスト可能なRubyサービスに置きます。コントローラーやビューへ埋め込みません。
- UIは任意のCSV列または利用者指定の固定値の対応付け、任意項目の選択、プレビュー、再利用可能な対応付けプロファイルに対応する方針です。
- 検証の根拠・適用範囲はdocs/VALIDATION_RULES.mdに記録します。BioSample固有の条件をMSSへ無条件に適用しないでください。

## 作業手順

- 単体テスト: bundle exec ruby test/lib/builder_test.rb
- Rails全体のテスト: bundle exec rails test
- 自動読込の確認: bundle exec rails zeitwerk:check
- Windowsの準備: ./bootstrap.ps1、Unixの準備: bash bootstrap.sh。依存関係とSQLiteをリポジトリ直下で準備します。アプリや別ディレクトリを新規生成しません。
- Stage 0は完了しています。rails newで生成した構成を保持し、重複するoverlayを復活させないでください。
- 小さな機能ブランチとPRを優先し、行・値・順序を保持する変換処理にはテストを追加します。codon_startに専用の値検証を加えず、空欄は省略し、それ以外の値は補正せず出力することを維持します。実行環境や公式Validatorの不足を正確に報告してください。
- 今後は公式MSS検証、版管理されたFeature/Qualifierカタログ、対応付けプロファイル保存、明示的な列結合を進めます。詳細はロードマップを参照してください。

## 公式資料

- https://www.ddbj.nig.ac.jp/ddbj/mss.html
- https://www.ddbj.nig.ac.jp/ddbj/file-format.html
- https://www.ddbj.nig.ac.jp/ddbj/qualifiers.html
- https://www.ddbj.nig.ac.jp/biosample/validation.html
- https://www.insdc.org/submitting-standards/feature-table/
