# frozen_string_literal: true

module DdbjMss
  # このアプリが生成するMSSの構造検査。汎用ANNパーサーや公式Validatorではない。
  class OutputValidator
    def self.errors(annotation:, sequences:, entries:)
      errors = []
      found = []
      current_feature = nil
      annotation.each_line.with_index(1) do |line, number|
        cells = line.chomp.split("\t", -1)
        if cells.length != 5
          errors << "ANN #{number}行: 5列のタブ区切りではありません"
          next
        end
        entry, feature, _location, qualifier, _value = cells
        current_feature = feature unless feature.empty?
        if feature == 'source'
          found << entry
          errors << "ANN #{number}行: Entry Nameは左端の第1列に記載してください" if entry.empty?
        elsif entries.include?(feature) && _location == 'source'
          errors << "ANN #{number}行: Entry Nameが第2列にずれています"
        end
        if qualifier == 'country' && current_feature == 'source'
          errors << "ANN #{number}行: sourceではcountryではなくgeo_loc_nameを使用してください"
        end
      end
      errors << 'ANN: エントリIDまたは順序が入力CSVと一致しません' unless found == entries
      records = sequences.scan(/^>([^\r\n]+)\n([ACGTRYSWKMBDHVN\n]+)\n\/\/\n/)
      errors << 'FASTA: エントリIDまたは順序が入力CSVと一致しません' unless records.map(&:first) == entries
      reconstructed = records.map { |entry, sequence| ">#{entry}\n#{sequence}\n//\n" }.join
      errors << 'FASTA: 各レコードの形式または//終端が不正です' unless reconstructed == sequences
      errors
    end
  end
end
