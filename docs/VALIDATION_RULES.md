# 入力検証と入力例

確認日: 2026-10-28。実装の規則版は2026-10-28です。

提供された「DDBJ BioSample validation rules.xlsx」（ruleシート、版1.1.0）と[BioSample公式検証案内](https://www.ddbj.nig.ac.jp/biosample/validation.html)を参考にしました。このアプリの出力先はMSSなので、共通する属性の規則を採用し、MSS固有の仕様を優先しています。BioSampleの検証を完全に再現するものではありません。

## 実装した検査

| 項目 | 検査・表示 | 根拠 |
| --- | --- | --- |
| collection_date | YYYY/M/Dは実在日を確認してISO形式へ整形し通知。ISO日付、日付範囲、UTC日時、未来日、前後関係。45553などのExcelシリアル値や旧形式の日付を拒否 | BS_R0007、BS_R0136、BS_R0040、DDBJ Qualifiers |
| 採取日・採取地の欠測 | 理由付きmissing表記を検査。通常の空欄や単なるmissingで必須条件を回避しない | BS_R0137 |
| geo_loc_name | 国・地域・海洋名の公開一覧との一致と、コロン以降の地域表記。歴史的名称は警告 | BS_R0008、BS_R0094 |
| lat_lon | N/S/E/W、緯度±90・経度±180、小数点以下最大8桁 | BS_R0009、BS_R0139 |
| テキスト | 印字可能なASCII、HTMLタグ、前後空白、source値の二重引用符を検査。自動修正しない | BS_R0058、BS_R0142、MSS形式 |
| mol_type / organelle | DDBJの許容値。organelleは初期値を入れず、必要時だけ選択 | DDBJ Qualifiers |
| altitude | 数値と単位m（例: 330.12 m） | DDBJ Qualifiers |
| specimen_voucher / bio_material | コロン区切りの構造と空要素。IDのみの形式も許容 | BS_R0116、BS_R0118、DDBJ Qualifiers |
| sex | BioSampleの統制語彙外は警告。MSSでは自由記述を許容 | BS_R0002、BS_R0138、DDBJ Qualifiers |
| 任意項目の欠測表記 | 有効にした任意項目について注意を表示 | BS_R0100 |
| ab_name | 姓とイニシャルの形式、64文字上限、カンマ直後の空白を検査 | DDBJファイル形式 |
| hold_date | 実在するYYYYMMDD、過去日、12月29日〜1月3日を検査。空欄は公開保留日なし | DDBJファイル形式・提供された登録時の指摘 |
| organism末尾のsp. | 新種提唱「はい」で識別子がなければエラー。「いいえ」や未確認では警告 | DDBJ生物名の記載方法 |
| CSV・出力構造 | 空行・列数不一致・重複ID・不正な配列、5列構造、先頭列のエントリ名、配列とのID順序一致、終端を検査 | MSS形式・登録時の指摘 |

国名のスナップショットはlib/ddbj_mss/data/geography.jsonにあります。取得元と確認日を同ファイルに保存しています。公式ページ上のCote d’Ivoireの曲がったアポストロフィは、ASCII入力に合わせて一覧内でのみ半角にしています。入力された値は自動置換しません。

入力欄にマウスを置くと入力例が表示されます。同じ説明は「入力例・注意点」を開いても読めます。キーボードやタッチ操作でも参照できます。CSV由来のエラーには行番号、エントリID、列名を付けます。任意項目の未選択列は出力・検証の対象にしません。

## 登録時の指摘への対応

- ab_nameは「Example,T.」のように入力します。複数名はセミコロンで区切ります。氏名を自動整形しません。現在の形式検査に合わない複合姓などは、公式表記を確認して規則を拡張する必要があります。
- 公開保留日はCOMMONのDATEへ出力します。年末年始の除外は今回提供された指摘に基づくローカル規則です。他の休業日・祝日は判定していません。
- sourceのエントリ名を第1列へ出力し、生成後にも列構造を検査します。
- collection_dateのYYYY/M/D形式だけは年月日を変えずYYYY-MM-DDへ整形します。月日順が曖昧な表記や不正日付は変換しません。
- collection_dateにExcelシリアル値が入っていた場合、元の採取日を確認してCSVを修正します。日付を推測して変換しません。
- ff_definitionは任意のsource項目としてメタ表記をそのまま出力します。SUBMITTERのphoneも任意入力として保持します。参照: https://www.ddbj.nig.ac.jp/ddbj/file-format.html （2026-10-30確認）。
- sourceのcountryは出力しません。CSVにcountry列があっても自動で意味を決めず、利用者がgeo_loc_nameへ対応付けます。SUBMITTERのcountryは引き続き使用します。
- 「Genus sp.」を一律に禁止しません。新種提唱の場合だけ識別子を要求します。分類の正当性や分類データベースへの登録状況は照会していません。
- 核由来かミトコンドリア由来かを遺伝子名から推測しません。organelleの既定値をなくしました。Featureのproductを遺伝子名で判定する検査は行いません。
- CDS、codon_start、transl_table、exonはCSV列または固定値からそのまま出力します。codon_startの値・読み枠・翻訳・遺伝暗号・終止コドンの検証や補正は行わず、実装予定もありません。codon_startの空欄も専用エラーにせず、Qualifierを省略します。
- FeatureはDDBJ推奨の[対応表](https://docs.google.com/spreadsheets/d/1qosakEKo-y9JjwUO_OFcmGCUfssxhbFAm5NXUAnT3eM/)にある42種類を用意しています。必須・任意・条件付きの表示は同表に基づきます。条件付きQualifierの組み合わせの意味は判定しません。
- Featureでは、指定列の存在、必須項目の空欄、ANNの列・行を壊す制御文字を検査します。Locationの空欄はそのFeatureを付けない指定です。Locationの構文・長さ・読み枠は解釈せず保持します。

## 適用しない条件と未検証事項

BioSampleのパッケージ必須属性、BioProjectとの対応、アクセッション照合、BioSample間の重複判定や登録件数制限はMSSのローカル変換へ適用していません。分類データベース、BioCollections、地理座標との照合も行いません。

提供された登録済みANN/FASTAは、ローカルで構造、件数、順序、日付表記を確認する参考にしました。実配列・連絡先・試料情報はリポジトリやテストへコピーしていません。同数の461エントリを使う回帰テストも架空データで生成しています。参考ファイルをそのまま現行規則の正解とすることは避けています。

この検査の成功はDDBJによる受理を保証しません。公式Validator / UMEによる検証は未実施です。

## 公式資料

- [DDBJ BioSampleの検証](https://www.ddbj.nig.ac.jp/biosample/validation.html)
- [MSSファイル形式](https://www.ddbj.nig.ac.jp/ddbj/file-format.html)
- [Qualifierの記載方法](https://www.ddbj.nig.ac.jp/ddbj/qualifiers.html)
- [採取地の国・地域名](https://www.ddbj.nig.ac.jp/ddbj/country.html)
- [生物名の記載方法](https://www.ddbj.nig.ac.jp/ddbj/organism.html)
