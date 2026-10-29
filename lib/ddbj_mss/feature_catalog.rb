# frozen_string_literal: true

require 'json'

module DdbjMss
  # DDBJの推奨Feature/Qualifier対応表。必須・条件付きは表示情報であり、生物学的検証ではない。
  class FeatureCatalog
    DATA = JSON.parse(File.read(File.join(__dir__, 'data', 'features.json'))).freeze
    FLAGS = %w[circular_RNA pseudo ribosomal_slippage trans_splicing].freeze
    PRIORITY = %w[product gene codon_start transl_table number note].freeze

    def self.features
      DATA.fetch('features')
    end

    def self.find(key)
      features.find { |feature| feature['key'] == key }
    end

    def self.fields(key)
      find(key).fetch('fields').sort_by do |field|
        [field['requirement'] == 'required' ? 0 : 1, PRIORITY.index(field['key']) || PRIORITY.length, field['key']]
      end
    end

    def self.qualifier_keys
      features.flat_map { |feature| feature['fields'].map { |field| field['key'] } }.uniq
    end

    def self.hint(key, footnote = nil)
      example = {
        'location' => '例 <1..>585、<19..>747、complement(1..100)、join(1..100,201..300)。空欄の行にはこのFeatureを付けません。座標の解釈・補正・配列長との照合は行いません。',
        'product' => '例 16S ribosomal RNA、cytochrome b、tyrosinase。CSVの値をそのまま出力します。',
        'gene' => '例 cytb、TYR。CSVの値をそのまま出力します。',
        'codon_start' => '例 1、2、3。値の範囲・読み枠・妥当性は検証も推定もしません。入力値をそのまま出力し、空欄なら省略します。',
        'transl_table' => '例 1、2。遺伝暗号表の選択・推定・検証は行いません。入力値をそのまま出力します。',
        'number' => '例 1、2。exonなどの番号を記載します。番号の順序や領域の妥当性は検証しません。',
        'translation' => '利用者が準備した翻訳配列を1セルに記載します。アプリは翻訳の生成・照合を行いません。',
        'note' => '補足を1セルに記載します。タブ・改行・制御文字は使用できません。'
      }.fetch(key, 'CSVの値または全行共通の固定値をそのまま出力します。タブ・改行・制御文字は使用できません。')
      example = '値なしQualifierです。CSVの1で付与、0または空欄で省略します。ANNの値欄は空欄で出力します。' if FLAGS.include?(key)
      [example, DATA.fetch('notes')[footnote]].compact.join(' ')
    end
  end
end
