# frozen_string_literal: true

require 'securerandom'
require 'fileutils'
require Rails.root.join('lib/ddbj_mss/builder').to_s

class SubmissionsController < ApplicationController
  MAX_UPLOAD_BYTES = 20 * 1024 * 1024
  DOWNLOADABLE = {
    'annotation.ann' => 'text/plain; charset=utf-8',
    'sequences.fasta' => 'text/plain; charset=utf-8',
    'manifest.tsv' => 'text/tab-separated-values; charset=utf-8'
  }.freeze

  def new; end

  def create
    upload = params[:csv_file]
    unless upload.is_a?(ActionDispatch::Http::UploadedFile)
      flash.now[:alert] = 'CSVファイルを指定してください'
      return render :new, status: :unprocessable_entity
    end
    content = upload.read(MAX_UPLOAD_BYTES + 1)
    if content.bytesize > MAX_UPLOAD_BYTES
      flash.now[:alert] = 'CSVファイルは20 MB以内にしてください'
      return render :new, status: :unprocessable_entity
    end
    DdbjMss::CsvInput.new(content)
    session[:ddbj_import_token] = SecureRandom.hex(16)
    directory = import_directory
    FileUtils.mkdir_p(directory)
    File.binwrite(directory.join('input.csv'), content)
    redirect_to current_submission_path
  rescue ArgumentError => e
    flash.now[:alert] = e.message
    render :new, status: :unprocessable_entity
  end

  def show
    @csv = load_csv
    @fields = DdbjMss::Catalog.source_fields
    @detected = detect_defaults
  rescue Errno::ENOENT
    redirect_to root_path, alert: 'CSVファイルを再アップロードしてください'
  end

  def export
    csv = load_csv
    # 再検証に失敗した際に、前回の出力を誤って保存させない。
    DOWNLOADABLE.each_key { |filename| FileUtils.rm_f(import_directory.join(filename)) }
    mapping_params = params.fetch(:mapping, ActionController::Parameters.new)
    mappings = DdbjMss::Catalog.source_fields.to_h do |field|
      config = mapping_params.fetch(field.key, ActionController::Parameters.new)
      [field.key, config.permit(:mode, :column, :value, :enabled).to_h]
    end
    raise ArgumentError, 'Featureの設定画面が更新されました。CSVを読み込み直して対応付けてください' if params.key?(:feature)
    result = DdbjMss::Builder.new(
      csv: csv,
      entry_column: params[:entry_column],
      sequence_column: params[:sequence_column],
      mappings: mappings,
      submitter: params.fetch(:submitter, ActionController::Parameters.new).permit(:ab_names, :contact, :email, :institute, :department, :country, :state, :city, :street, :zip).to_h,
      reference: params.fetch(:reference, ActionController::Parameters.new).permit(:title, :ab_names, :status, :year, :journal, :volume, :start_page, :end_page).to_h,
      features: feature_configs,
      hold_date: params[:hold_date],
      new_species: params[:new_species].presence || 'unspecified'
    ).build

    @errors = result.errors
    @warnings = result.warnings
    if result.valid?
      File.binwrite(import_directory.join('annotation.ann'), result.annotation)
      File.binwrite(import_directory.join('sequences.fasta'), result.sequences)
      File.binwrite(import_directory.join('manifest.tsv'), result.manifest)
      @count = csv.rows.length
    end
    render :result, status: result.valid? ? :ok : :unprocessable_entity
  rescue ArgumentError => e
    @errors, @warnings = [e.message], []
    render :result, status: :unprocessable_entity
  rescue Errno::ENOENT
    redirect_to root_path, alert: 'CSVファイルを再アップロードしてください'
  end

  def feature_template
    csv = load_csv
    content = DdbjMss::FeatureMappings.new(feature_configs, csv.columns).csv_template(csv)
    send_data content, type: 'text/csv; charset=utf-8', disposition: :attachment, filename: 'feature_columns.csv'
  rescue ArgumentError => e
    @errors, @warnings = [e.message], []
    render :result, status: :unprocessable_entity
  rescue Errno::ENOENT
    redirect_to root_path, alert: 'CSVファイルを再アップロードしてください'
  end

  def download
    filename = params[:filename]
    raise ActionController::RoutingError, 'Not Found' unless DOWNLOADABLE.key?(filename)

    path = import_directory.join(filename)
    raise ActionController::RoutingError, 'Not Found' unless path.file?

    send_file path, type: DOWNLOADABLE.fetch(filename), disposition: :attachment, filename: filename
  rescue Errno::ENOENT
    redirect_to root_path, alert: '出力ファイルがありません'
  end

  private

  def feature_configs
    raw = params[:features]
    return [] if raw.nil?
    unless raw.is_a?(ActionController::Parameters) && raw.keys.size <= DdbjMss::FeatureMappings::MAX_FEATURES
      raise ArgumentError, 'Featureの設定が不正です（100件以内）'
    end
    fields = DdbjMss::FeatureCatalog.qualifier_keys.to_h { |key| [key, %i[mode column value enabled]] }
    raw.values.map do |config|
      raise ArgumentError, 'Featureの対応付けが不正です' unless config.is_a?(ActionController::Parameters)
      config.permit(:type, location: %i[mode column value], qualifiers: fields).to_h
    end
  end

  def import_directory
    token = session[:ddbj_import_token].to_s
    raise Errno::ENOENT unless token.match?(/\A[a-f0-9]{32}\z/)

    Pathname.new(Rails.configuration.x.ddbj_import_root).join(token)
  end

  def load_csv
    DdbjMss::CsvInput.new(File.binread(import_directory.join('input.csv')))
  end

  def detect_defaults
    guessed = {
      'entry_column' => %w[entry_id record_id id],
      'sequence_column' => %w[sequence seq dna_sequence],
      'organism' => %w[organism species taxon],
      'collection_date' => %w[collection_date date sampling_date],
      'geo_loc_name' => %w[geo_loc_name locality location place],
      'isolate' => %w[isolate sample_id sample]
    }
    guessed.transform_values do |candidates|
      candidates.find { |c| @csv.columns.include?(c) } || ''
    end
  end
end
