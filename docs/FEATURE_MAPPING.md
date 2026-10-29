# FeatureとQualifierの対応付け

このアプリはCSVからMSS用ANNとFASTAを作成する変換ツールです。codon_start、読み枠、翻訳、遺伝暗号、終止コドン、Locationの生物学的な検証・補正・推定は行わず、実装予定もありません。

## 設定手順

1. CSVを読み込み、source項目とエントリID・塩基配列を対応付けます。
2. 「追加するFeature」でCDS、rRNA、exonなどを選び、「Featureを追加」を押します。
3. Locationに、座標が入っているCSV列を選びます。例: CDS_1_location。
4. 出力したいQualifierをチェックし、その値が入っているCSV列を選びます。例: codon_start → CDS_1_codon_start。
5. 必要なら同じFeatureも繰り返し追加します。追加した順に出力します。不要な設定は「このFeatureを削除」で外せます。

CSV列名にDDBJ項目名を使う必要はありません。「読み枠」「領域」などの日本語列名も選べます。項目名と一致する列は候補として初期選択しますが、任意Qualifierのチェックは利用者が行います。列名候補の優先順位は、種類_同種の追加順_項目名、種類_項目名、項目名です。

## 行ごとのFeatureの有無

Locationのセルが空欄なら、その行の当該Feature全体を省略します。配列やsourceは省略しません。この方式で、CDSのみの配列、CDSとexonを持つ配列、rRNAを持つ配列を同じCSVへ記載できます。

Locationは利用者が用意します。<1..>585、complement(1..100)、join(1..100,201..300)などの文字列をそのまま出力します。座標の計算、鎖方向・領域・配列長の整合性確認はしません。

Qualifierは、選択した項目だけを出力します。空欄の値は省略します。ただし対応表で必須とされた項目の空欄は、Featureを出力する行ではエラーになります。codon_startはこの必須検査の対象ではなく、空欄なら省略します。値を指定した場合も範囲・正しさを検査せず、前後空白なども含めて保持します。

値なしQualifier（pseudo、circular_RNA、ribosomal_slippage、trans_splicing）は、CSVの1で付与し、0または空欄で省略します。ANNではQualifier名を記載し、値欄を空欄にします。

## CSVに列がない場合

1. Featureを追加します。
2. 必要なQualifierをチェックします。取得方法は「CSV列」のままにします。
3. 「Feature用の空列を追加したCSVを保存」を押します。列の選択や登録者情報が未入力でも保存できます。
4. 保存したfeature_columns.csvの空欄へ実データを入力します。
5. CSVを読み込み直し、必要なFeatureを再追加して対応付けます。

不足する列だけを末尾へ追加します。既存の列とセル、入力順序を保持し、値は補いません。Featureの同種追加順に、CDS_1_location、CDS_1_codon_start、CDS_2_locationなどの名前を付けます。同名の既存列は上書きしません。すでに有効なCSV列へ対応付けた項目や「固定値」を使う項目には、新しい列を作りません。

## 入力例

[examples/features.csv](../examples/features.csv)は架空の変換テスト用データです。生物学的に正しいアノテーションを示すものではありません。

| 行 | 追加するFeature | 確認できること |
| --- | --- | --- |
| SYNTHETIC_CDS01 | CDS | codon_start=1、transl_table=2を保持 |
| SYNTHETIC_CDS02 | CDS、exonを2件 | codon_start=2、transl_table=1、異なるexon領域を保持 |
| SYNTHETIC_RRNA01 | rRNA | CDS・exonはLocation空欄のため省略 |

このCSVではCDS、exon、exon、rRNAの順に追加し、各Featureの使用するQualifierをチェックします。末尾が同じ列でも、exon_1_*とexon_2_*は別の設定へ対応付けてください。

## 項目一覧と検査の範囲

[DDBJ Feature/Qualifier対応表](https://docs.google.com/spreadsheets/d/1qosakEKo-y9JjwUO_OFcmGCUfssxhbFAm5NXUAnT3eM/)の2026-10-29確認分を、lib/ddbj_mss/data/features.jsonへ保存しています。source以外の42種類を対象とし、◎を必須、○を任意、脚注番号を条件付きとして表示します。[DDBJのFeature案内](https://www.ddbj.nig.ac.jp/ddbj/features.html)から参照されている表です。

条件付きの組み合わせは説明のみで、自動判定しません。たとえばexonのgeneとnumberはこの表では任意ですが、登録内容やDDBJ担当者の指示に合わせて選択してください。INSDCで可能なすべてのFeature・Qualifierを網羅するものではありません。

形式面では、指定列の存在、必須項目の空欄、タブ・改行・制御文字、ANNの5列構造と配列IDの一致を確認します。codon_start専用の検証はありません。DDBJ側の受理を判断する機能ではありません。
