# frozen_string_literal: true

require 'csv'

module DdbjMss
  class CsvInput
    attr_reader :columns, :rows

    def initialize(csv_content)
      text = csv_content.to_s.dup.force_encoding(Encoding::UTF_8)
      raise ArgumentError, 'CSVはUTF-8で保存してください' unless text.valid_encoding?

      text.delete_prefix!("\uFEFF")
      records = CSV.parse(text, liberal_parsing: false)
      headers = records.shift
      raise ArgumentError, 'CSVにヘッダーがありません' unless headers&.any?
      raise ArgumentError, 'ヘッダー名は空欄にできません' if headers.any? { |h| h.to_s.strip.empty? }
      raise ArgumentError, '同じヘッダー名が重複しています' if headers.uniq.length != headers.length
      raise ArgumentError, 'CSVにデータ行がありません' if records.empty?

      @columns = headers.freeze
      @rows = records.each_with_index.map do |values, index|
        if values.length != headers.length
          raise ArgumentError, "CSV #{index + 2}行: 列数がヘッダーの#{headers.length}列と一致しません（#{values.length}列）。区切り文字や空行を確認してください"
        end
        headers.zip(values.map(&:to_s)).to_h
      end.freeze
    rescue CSV::MalformedCSVError => e
      raise ArgumentError, "CSV形式を確認してください: #{e.message}"
    end
  end
end
