# frozen_string_literal: true

require 'date'
require 'json'

module DdbjMss
  # BioSampleの共通項目を参考にしたMSS向けローカル検査。公式検証の代替ではない。
  class ValidationRules
    VERSION = '2026-10-30'
    GEOGRAPHY = JSON.parse(File.read(File.join(__dir__, 'data', 'geography.json'))).freeze
    MISSING_REASONS = [
      'missing: lab stock', 'missing: synthetic construct', 'missing: human-identifiable',
      'missing: endangered species', 'missing: sample group', 'missing: control sample',
      'missing: third party data', 'missing: data agreement established pre-2023'
    ].freeze
    MOL_TYPES = ['genomic DNA', 'genomic RNA', 'mRNA', 'tRNA', 'rRNA', 'transcribed RNA',
                 'other RNA', 'other DNA', 'viral cRNA', 'unassigned DNA', 'unassigned RNA'].freeze
    ORGANELLES = %w[mitochondrion mitochondrion:kinetoplast hydrogenosome plastid:chloroplast
                   plastid:apicoplast plastid:chromoplast plastid:cyanelle plastid:leucoplast
                   plastid:proplastid plastid chromatophore nucleomorph nitroplast].freeze
    BIOSAMPLE_SEX = ['male', 'female', 'pooled male and female', 'neuter', 'hermaphrodite',
                    'intersex', 'not determined', 'missing', 'not applicable', 'not collected'].freeze

    def initialize(today: Time.now.getlocal('+09:00').to_date)
      @today = today
    end

    # 年月日がすべて明示されたスラッシュ形式だけをISO形式へ整える。
    # 不正な日付や曖昧な表記は変更せず、通常の検査でエラーにする。
    def normalize_collection_date(value)
      match = %r{\A([1-9]\d{3})/(\d{1,2})/(\d{1,2})\z}.match(value)
      return value unless match
      year, month, day = match.captures.map(&:to_i)
      return value unless Date.valid_date?(year, month, day)

      format('%04d-%02d-%02d', year, month, day)
    end

    # 値の補正や推測は行わない。呼出側がCSV行番号とフィールド名を付ける。
    def source(key, value, errors:, warnings:, new_species: 'unspecified')
      text(key, value, errors)
      return if value.empty?

      if %w[collection_date geo_loc_name].include?(key)
        if MISSING_REASONS.include?(value)
          warnings << "#{key}: pre-2023の欠測理由は新規登録には使用しないでください" if value.end_with?('pre-2023')
          return
        end
        if missing?(value)
          errors << "#{key}: 欠測時は所定の理由付き missing: ... を記載してください（例 missing: control sample）"
          return
        end
      elsif missing?(value)
        warnings << "#{key}: 任意項目の値がない場合は空欄または出力対象外にしてください"
      end

      case key
      when 'collection_date' then collection_date(value, errors)
      when 'geo_loc_name' then geography(value, errors, warnings)
      when 'lat_lon' then coordinates(value, errors)
      when 'mol_type'
        errors << 'mol_type: 規定値から選択してください（例 genomic DNA）。rRNA遺伝子のDNAにもgenomic DNAを使用します' unless MOL_TYPES.include?(value)
      when 'organelle'
        errors << "organelle: #{value.inspect} は規定値ではありません。対応するCSV列を確認するか、固定値の候補（例 mitochondrion、plastid:chloroplast）から選択してください。核ゲノム由来は空欄または出力対象外にしてください" unless ORGANELLES.include?(value)
      when 'altitude'
        errors << 'altitude: 数値と半角空白とmで記載してください（例 -12.5 m）' unless value.match?(/\A-?\d+(?:\.\d+)? m\z/)
      when 'specimen_voucher', 'bio_material'
        parts = value.split(':', -1)
        unless (1..3).cover?(parts.length) && parts.all? { |part| !part.strip.empty? }
          errors << "#{key}: [機関コード:[コレクションコード:]]標本IDの形式で、各区切りの値を記載してください"
        end
      when 'sex'
        # MSSのsexは自由記述。BioSample側の列挙値だけでMSS出力を禁止しない。
        warnings << 'sex: BioSampleの規定値にはありません。MSSでは自由記述ですが内容を確認してください' unless BIOSAMPLE_SEX.include?(value)
      when 'organism'
        if value.match?(/\bsp\.\z/)
          if new_species == 'yes'
            errors << 'organism: 新種提唱予定の未確定名はsp.の後ろに識別子を記載してください（例 Examplegenus sp. OTU001）'
          else
            warnings << 'organism: sp.で終わる未同定名です。新種提唱しない場合は使用可能ですが、提唱予定の場合は識別子が必要です'
          end
        end
      end
    end

    def text(label, value, errors, quotes: false)
      errors << "#{label}: 前後の空白を取り除いて入力してください（自動補正しません）" if value != value.strip
      errors << "#{label}: 半角の印字可能なASCII文字で入力してください（全角文字・制御文字は使用不可）" unless value.match?(/\A[\x20-\x7E]*\z/)
      errors << "#{label}: HTMLタグは使用できません" if value.match?(/<\/?[A-Za-z][^>]*>/)
      errors << "#{label}: ダブルクォーテーションは使用できません" if !quotes && value.include?('"')
    end

    def common(submitter:, reference:, hold_date:, new_species:, errors:, warnings:)
      { 'SUBMITTER' => submitter, 'REFERENCE' => reference }.each do |label, values|
        values.each do |key, value|
          # セミコロンの前後の空白は、複数著者を区切るUI上の表記として扱う。
          text("#{label} #{key}", value.to_s, errors, quotes: true) unless key == 'ab_names'
        end
        next unless values.key?('ab_names')
        names = values['ab_names'].to_s.split(';', -1)
        names.each_with_index do |raw, index|
          name = raw.strip
          if name.empty?
            errors << "#{label} ab_name（#{index + 1}人目）: 空の著者名があります" if names.length > 1
            next
          end
          if name.match?(/,\s/)
            errors << "#{label} ab_name（#{index + 1}人目）: カンマ直後の空白は不可です（例 Example,T.）"
          end
          unless name.match?(/\A[A-Za-z][A-Za-z.'-]*,(?:[A-Z]\.)+(?:-[A-Z]\.)*\z/) && name.length <= 64
            errors << "#{label} ab_name（#{index + 1}人目）: 姓,頭文字.の形式で64文字以内にしてください（例 Example,T.A.）"
          end
        end
      end
      year = reference['year'].to_s
      errors << 'REFERENCE year: 西暦4桁で入力してください' unless year.empty? || year.match?(/\A[1-9]\d{3}\z/)
      unless %w[unspecified yes no].include?(new_species)
        errors << 'organism: 新種提唱予定の選択が不正です'
      end
      release_date(hold_date, errors) unless hold_date.empty?

    end

    private

    def missing?(value)
      %w[missing unknown].include?(value.downcase) ||
        ['not collected', 'not applicable'].include?(value.downcase) || value.downcase.start_with?('missing:')
    end

    # 年・月の精度を補完せず、比較用の範囲だけを計算する。
    def date_bounds(value)
      match = /\A([1-9]\d{3})(?:-(\d{2})(?:-(\d{2}))?)?(?:T(\d{2})(?::(\d{2})(?::(\d{2}))?)?Z)?\z/.match(value)
      return unless match
      year, month, day, hour, minute, second = match.captures
      return if hour && !day
      y, m, d = year.to_i, (month || '1').to_i, (day || '1').to_i
      return unless Date.valid_date?(y, m, d)
      return if hour && (hour.to_i > 23 || minute.to_i > 59 || second.to_i > 59)
      low = DateTime.new(y, m, d, hour.to_i, minute.to_i, second.to_i)
      high = if !month
        DateTime.new(y, 12, 31, 23, 59, 59)
      elsif !day
        DateTime.new(y, m, Date.new(y, m, -1).day, 23, 59, 59)
      elsif !hour
        DateTime.new(y, m, d, 23, 59, 59)
      elsif !minute
        DateTime.new(y, m, d, hour.to_i, 59, 59)
      elsif !second
        DateTime.new(y, m, d, hour.to_i, minute.to_i, 59)
      else
        low
      end
      [low, high]
    end

    def collection_date(value, errors)
      pieces = value.split('/', -1)
      bounds = pieces.map { |part| date_bounds(part) }
      unless (1..2).cover?(pieces.length) && bounds.all?
        errors << 'collection_date: 実在するISO日付を入力してください（例 2024-05-01、2024-05、2024、UTCのZ付き日時、開始/終了）。Excelの数値日付や旧式の01-May-2024は不可です'
        return
      end
      if bounds.any? { |low, _high| low.to_date > @today }
        errors << 'collection_date: 未来の採集日は入力できません'
      end
      if bounds.length == 2 && bounds.first.first > bounds.last.last
        errors << 'collection_date: 期間の開始が終了より後になっています'
      end
    end

    def geography(value, errors, warnings)
      country, detail = value.split(':', 2)
      if !GEOGRAPHY['current'].include?(country) && !GEOGRAPHY['historical'].include?(country)
        errors << 'geo_loc_name: 国・海域名を規定リストの表記で入力してください（例 Japan: Nagano、Pacific Ocean）。sourceのcountryは使用しません'
      elsif GEOGRAPHY['historical'].include?(country)
        warnings << 'geo_loc_name: 旧国名です。採集時点の場所を示す表記として適切か確認してください'
      end
      if value.count(':') > 1 || (detail && detail.strip.empty?)
        errors << 'geo_loc_name: 国名、または国名: 詳細地名の形式で1地点を記載してください'
      end
    end

    def coordinates(value, errors)
      m = /\A(\d{1,2}(?:\.\d{1,8})?) ([NS]) (\d{1,3}(?:\.\d{1,8})?) ([EW])\z/.match(value)
      unless m && m[1].to_f <= 90 && m[3].to_f <= 180
        errors << 'lat_lon: 例 35.12 N 138.45 E の形式で、緯度0〜90・経度0〜180、小数8桁以内にしてください'
      end
    end

    def release_date(value, errors)
      unless value.match?(/\A[1-9]\d{7}\z/) && Date.valid_date?(value[0, 4].to_i, value[4, 2].to_i, value[6, 2].to_i)
        errors << 'DATE hold_date: 実在する日付を半角8桁YYYYMMDDで入力してください（例 20271115）'
        return
      end
      date = Date.strptime(value, '%Y%m%d')
      errors << 'DATE hold_date: 公開予定日は今日以降を指定してください' if date < @today
      if (date.month == 12 && date.day >= 29) || (date.month == 1 && date.day <= 3)
        errors << 'DATE hold_date: 12月29日〜1月3日は年末年始の休業期間です。この期間を避けて指定してください'
      end
    end
  end
end
