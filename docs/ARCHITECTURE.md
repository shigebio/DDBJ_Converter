# 設計

リポジトリ直下にRails 8.1.4のアプリを配置しています。rails new . でフレームワークの構成を生成した後、従来のrails_overlay/を移行しました。二重管理を避けるためoverlayディレクトリは削除しています。

- app/controllers/submissions_controller.rb: CSV受付、セッション単位の保存、検証呼出し、ダウンロード。
- app/views/submissions/: 日本語ERB画面。Hotwireはimportmap経由でローカル配信します。
- lib/ddbj_mss/: Railsに依存しないCSV解析、Qualifierカタログ、検証とMSS出力。
- test/lib/: 変換処理の単体テスト。
- test/integration/: CSVアップロードからファイル保存までのHTTP結合テスト。
- storage/: SQLite。現段階ではマッピング保存用のテーブルはありません。

処理の流れは、CSV受付 → 文字コード・ヘッダー検査 → ローカル保存 → プレビュー → 対応付けと共通情報の入力 → Rubyによる検証 → ファイル生成 → 利用者による公式DDBJ検証です。

CSVの1行が1エントリとなり、同一配列を自動統合しません。配列は大文字化します。出力はヘッダーなし5列アノテーションと、//終端のMSS配列の2種類です。manifest.tsvは生成・配布しません。CSV行番号は検証エラーに表示し、配列ダイジェストは同一配列の検出に内部でのみ使用します。

CSVと出力の保存先はconfig.x.ddbj_import_root（標準: tmp/ddbj_mss_imports）です。32桁のランダムトークンをセッションに保持し、そのサブディレクトリだけを参照します。ダウンロードはANN・FASTAの2ファイルだけに限定しています。再生成前に前回の出力を無効化し、検証エラーがあれば保存可能な出力を残しません。テストでは保存先を一時ディレクトリへ変更し、終了後に削除します。

直接起動ではサーバーをループバックへバインドします。Composeではコンテナ内を0.0.0.0で待ち受け、ホストの公開先を127.0.0.1へ限定します。Hostヘッダーはlocalhostと127.0.0.1へ制限します。Rails標準のCSRF保護とERBのHTMLエスケープを利用します。マッピング・連絡先などのフォーム値はログから除外します。アップロードの上限は20 MBです。自動削除、公開ホスティング、公式Validator連携は未実装です。

生成フォームはStimulusのvalidation_controller.jsで非同期送信します。サーバーは同じ検証処理を実行し、JSONでエラー情報とエスケープ済みの結果HTMLを返します。フォームは置換せず、結果領域と欄の近くの説明だけを更新します。Feature追加・削除を含めて入力の変更を追跡し、送信後に編集された入力へ古い結果を表示しません。通常のHTML送信には、入力を復元したフォームを返します。CSRF保護はどちらにも適用します。Feature用CSVの正常応答は添付ファイルです。

## 検証と入力案内の分担

- csv_input.rb: UTF-8、ヘッダー、空行、列数などのCSV構造。
- validation_rules.rb: 採取日・採取地・緯度経度、共通情報などの値の検査。
- data/geography.json: 出典・確認日付きの国・地域・海洋名一覧。
- builder.rb: 対応付け、行番号と列名を伴うエラー収集、MSS生成。エラーがあれば部分出力を返しません。
- output_validator.rb: このアプリの生成形式について、5列構造、sourceの位置、ANNとFASTAのID順序・終端を再検査。任意の外部ANNを読み込む汎用Validatorではありません。
- validation_feedback.rb: 検証メッセージをCSV行・ID・項目・元の入力値・フォーム欄へ関連付ける表示用アダプター。検査規則は変更しません。
- guidance.rbとsubmissions_helper.rb: 入力例を一元管理し、title属性と展開可能な説明へ同じ内容を表示。

BioSampleの規則はMSSに適用できる範囲で取り入れます。詳細は[VALIDATION_RULES.md](VALIDATION_RULES.md)を参照してください。

## Featureの対応付け

feature_catalog.rbとdata/features.jsonに、DDBJ推奨対応表の42種類のFeatureと必須・任意・条件付きQualifierを保存しています。features_controller.js（Stimulus）はERBのtemplateを複製し、固有番号を付けてFeatureを追加・削除します。未選択のFeatureは送信しません。CSVの列名はHTMLとして再解釈しません。

FeatureMappingsはCSVの各行からLocationと選択したQualifierを解決し、追加順に出力します。同じ種類を複数追加でき、Locationが空欄ならその行の当該Featureを省略します。座標の解釈やcodon_startの検証・推定は行いません。値なしQualifierのみ、入力の1を空値のQualifier行へ変換し、0と空欄を省略します。

feature_templateのPOSTは選択したFeature用の不足する列をCSV末尾へ追加して返します。元ファイル・既存セル・入力順序を保持し、欠けた値は補いません。テンプレート作成時には登録者情報やQualifierの列選択の完了は要求しません。

## エラー後の入力保持

生成・Feature用CSV保存のPOST時に、許可した入力項目だけをform_state.jsonへ原子的に保存します。保存先はCSVと同じセッション専用ディレクトリで、Cookieには入力値を格納しません。認証トークンなどのフォーム制御用パラメーターも保存しません。

対応付け画面のGETで読み込み、通常の入力欄と追加済みFeatureをERBで復元します。Featureの順序と各項目の値を保持し、空欄・未チェック・削除済みFeatureも最新の送信内容で置き換えます。別セッションには共有せず、新しいCSVのアップロードでは新しい作業ディレクトリを使います。送信前の入力を自動保存する機能ではありません。
