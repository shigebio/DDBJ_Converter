# frozen_string_literal: true

module DdbjMss
  # 対応済みのsource項目。INSDC Feature Table全体を網羅するものではない。
  class Catalog
    Field = Struct.new(:key, :label, :required, :default_mode, :default_value, keyword_init: true)

    SOURCE_FIELDS = [
      Field.new(key: 'organism', label: '学名', required: true, default_mode: 'column'),
      Field.new(key: 'mol_type', label: '分子の種類', required: true, default_mode: 'constant', default_value: 'genomic DNA'),
      Field.new(key: 'collection_date', label: '採集日（原則必須）', required: true, default_mode: 'column'),
      Field.new(key: 'geo_loc_name', label: '採集地（原則必須）', required: true, default_mode: 'column'),
      Field.new(key: 'isolate', label: '個体・サンプルID', required: false, default_mode: 'column'),
      Field.new(key: 'specimen_voucher', label: '証拠標本番号', required: false, default_mode: 'column'),
      Field.new(key: 'organelle', label: '細胞小器官', required: false, default_mode: 'constant'),
      Field.new(key: 'lat_lon', label: '緯度・経度', required: false, default_mode: 'column'),
      Field.new(key: 'altitude', label: '標高', required: false, default_mode: 'column'),
      Field.new(key: 'collected_by', label: '採集者', required: false, default_mode: 'column'),
      Field.new(key: 'sex', label: '性別', required: false, default_mode: 'column'),
      Field.new(key: 'dev_stage', label: '発生段階', required: false, default_mode: 'column'),
      Field.new(key: 'tissue_type', label: '組織', required: false, default_mode: 'column'),
      Field.new(key: 'isolation_source', label: '試料由来', required: false, default_mode: 'column'),
      Field.new(key: 'PCR_primers', label: 'PCRプライマー', required: false, default_mode: 'column'),
      Field.new(key: 'haplotype', label: 'ハプロタイプ', required: false, default_mode: 'column'),
      Field.new(key: 'haplogroup', label: 'ハプログループ', required: false, default_mode: 'column'),
      Field.new(key: 'clone', label: 'クローンID', required: false, default_mode: 'column'),
      Field.new(key: 'bio_material', label: '保存生物材料ID', required: false, default_mode: 'column'),
      Field.new(key: 'ff_definition', label: '配列の定義文（DDBJ）', required: false, default_mode: 'column'),
      Field.new(key: 'note', label: '備考', required: false, default_mode: 'column')
    ].freeze

    def self.source_fields = SOURCE_FIELDS
  end
end
