# frozen_string_literal: true

module DdbjMss
  # 画面の入力例と説明を一か所で管理する。値そのものは自動入力しない。
  class Guidance
    FIELDS = {
      'csv_file' => 'UTF-8のCSV。先頭行は列名、1行につき1配列、20 MB以内。例 entry_id,sequence,organism,collection_date,geo_loc_name。Excelの数値日付は自動変換しません。',
      'entry_column' => '例 SAMPLE001_16S。英数字・_・.・-で32文字以内、重複不可。ANNの第1列とFASTAのIDに同じ値を出力します。',
      'sequence_column' => '例 ACGTRYSWKMBDHVN。IUPAC DNA文字のみ。空白・ハイフンは不可。出力は大文字化し、同一配列でも別IDは保持します。',
      'organism' => '例 Examplegenus species、Examplegenus sp. OTU001。新種提唱予定のsp.名には識別子が必要です。提唱しない未同定名のGenus sp.は許容します。Taxonomyへの登録状況は自動照合しません。',
      'mol_type' => '例 genomic DNA。rRNA遺伝子（rDNA）の塩基配列もgenomic DNAです。RNA由来のcDNAでは試料に応じてmRNAなどを選びます。',
      'collection_date' => '2024/9/18のようなYYYY/M/Dは実在日を確認し2024-09-18へ整形して出力します（CSVは変更しません）。例 2024-05-01、2024-05、2024、2024-05-01T12:30Z、2024-05/2024-06。未来日や45553のようなExcel数値日付は不可。欠測時は理由付きのmissing: control sampleなどを選び、日付を推測しないでください。',
      'geo_loc_name' => '例 Japan: Nagano、Pacific Ocean。国・海域名は公式リストの表記に合わせ、1地点を記載します。sourceの旧countryはgeo_loc_nameへ対応付けます。欠測時はmissing: control sampleなどの所定理由が必要です。',
      'isolate' => '例 SAMPLE001。研究内で試料を区別する識別子を記載します。配列が同一でも別試料を統合しません。',
      'specimen_voucher' => '例 TEST:Mamm:001、personal:Example:001。[機関コード:[コレクションコード:]]標本ID。これは書式例であり、機関コードの実在確認は別途必要です。',
      'organelle' => '核ゲノム由来は出力不要です。混在CSVではsource_organelleなどの列を選び、核由来の行は空欄にすると省略します。全行共通なら固定値の候補（例 mitochondrion、plastid:chloroplast）、または出力しないを選択します。遺伝子名から由来を推定しません。',
      'lat_lon' => '例 35.12 N 138.45 E。緯度0〜90、経度0〜180、小数8桁以内。符号ではなくN/S・E/Wを使います。国との地理的一致は自動照合しません。',
      'altitude' => '例 330.12 m、-12.5 m。海面基準の標高を数値・半角空白・mで記載します。',
      'collected_by' => '例 Test Example。採集者の氏名または団体名を半角英字で記載します。',
      'sex' => '例 male、female、hermaphrodite。MSSでは自由記述です。BioSampleの候補外は警告に留めます。適用できない生物には出力しません。',
      'dev_stage' => '例 adult、larva。試料の発生段階を記載します。',
      'tissue_type' => '例 liver、muscle。配列を得た組織を記載します。',
      'isolation_source' => '例 freshwater sediment。試料を得た環境・由来を記載します。',
      'PCR_primers' => '例 fwd_name: F1, fwd_seq: acgtryn, rev_name: R1, rev_seq: acgt。実際のプライマー配列を記載します。ここではPCR条件やプライマーの適合性は検証しません。',
      'haplotype' => '例 H01。実際の解析で付けたハプロタイプ識別子を記載します。',
      'haplogroup' => '例 HG01。実際の解析で定めたハプログループを記載します。',
      'clone' => '例 CLONE001。配列を得たクローンの識別子を記載します。',
      'bio_material' => '例 TEST:COLL:001。[機関コード:[コレクションコード:]]材料ID。機関コードの実在確認は別途必要です。',
      'ff_definition' => '例 @@[organism]@@ @@[isolate]@@ mitochondrial cytb gene, partial cds。DDBJ用の定義文です。選択した場合だけ出力し、@@[...]@@を含む入力値を保持します。',
      'note' => '例 Synthetic example for testing。補足を半角英数字で記載します。HTML・タブ・改行は使用しません。',
      'new_species' => '未同定名で新種を提唱する予定があるかを指定します。「予定あり」の場合、sp.の後ろの識別子を検査します。既存の確定学名を自動変更しません。',
      'feature_type' => 'CDS、rRNA、exonなどから任意に追加します。同じ種類も複数追加可能です。各FeatureのLocationとQualifierをCSV列へ対応付けます。codon_startなどの生物学的な妥当性は検証しません。',
      'ab_names' => '例 Example,T.; Sample,A.B.。姓,頭文字.の形式で、カンマ直後に空白を入れません。複数名はセミコロン区切り。氏名を自動修正しません。',
      'contact' => '例 Test Example。連絡担当者のフルネームをローマ字で入力します。',
      'email' => '例 test@example.invalid（架空の検証用）。本登録では連絡可能なメールアドレスを入力します。',
      'phone' => '例 81-00-0000-0000（架空の例）。連絡先の電話番号を国番号付きで入力します。任意項目で、空欄は出力しません。',
      'institute' => '例 Example Institute。所属機関名を英語で入力します。',
      'department' => '例 Department of Biology。所属部局を英語で入力します。不要なら空欄。',
      'country' => '例 Japan。登録者の連絡先の国です。SUBMITTERのcountryは廃止されておらず、sourceのgeo_loc_nameとは別の項目です。',
      'state' => '例 Nagano。登録者の連絡先の都道府県・州を記載します。',
      'city' => '例 Example City。登録者の連絡先の市区町村を記載します。',
      'street' => '例 1-2-3 Example Street。登録者の連絡先の番地等を記載します。',
      'zip' => '例 000-0000（架空の例）。本登録では実際の郵便番号を記載します。',
      'reference_title' => '例 Synthetic rRNA sequence study。未発表でも英語の論文タイトルを入力します。',
      'reference_status' => '未発表はUnpublished。掲載決定はIn pressで誌名必須。掲載済みはPublishedで誌名・巻・開始ページ・終了ページが必須です。',
      'year' => '例 2024。西暦4桁。未発表なら空欄で構いません。',
      'journal' => '例 Example Journal（架空の例）。本登録ではPubMedまたはISO準拠の誌名を記載します。',
      'volume' => '例 12。掲載済みの場合は必須です。',
      'start_page' => '例 101。掲載済みの場合は必須です。',
      'end_page' => '例 110。掲載済みの場合は必須です。',
      'hold_date' => '例 20271115。半角8桁YYYYMMDD、今日以降。12月29日〜1月3日を避けて指定します。空欄ならCOMMONのDATEを出力せず、登録後の即時公開を希望する扱いです。',
      'export' => '入力内容を検証し、エラーがない場合にANN・FASTAを作成します。公式Validatorでの確認は別途必要です。'
    }.freeze

    def self.fetch(key)
      FIELDS.fetch(key.to_s)
    end
  end
end
