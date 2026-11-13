# frozen_string_literal: true

require 'securerandom'
require 'fileutils'
require 'json'
require 'active_support/core_ext/file/atomic'
require Rails.root.join('lib/ddbj_mss/builder').to_s
require Rails.root.join('lib/ddbj_mss/validation_feedback').to_s

class SubmissionsController < ApplicationController
  MAX_UPLOAD_BYTES = 20 * 1024 * 1024
  DOWNLOADABLE = {
    'annotation.ann' => 'text/plain; charset=utf-8',
    'sequences.fasta' => 'text/plain; charset=utf-8'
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
    prepare_form
  rescue Errno::ENOENT
    redirect_to root_path, alert: 'CSVファイルを再アップロードしてください'
  end

  def export
    csv = @csv = load_csv
    # 再検証に失敗した際に、前回の出力を誤って保存させない。
    DOWNLOADABLE.each_key { |filename| FileUtils.rm_f(import_directory.join(filename)) }
    form_state = @form_state = save_form_state
    raise ArgumentError, 'Featureの設定画面が更新されました。CSVを読み込み直して対応付けてください' if params.key?(:feature)
    result = DdbjMss::Builder.new(
      csv: csv,
      entry_column: form_state['entry_column'],
      sequence_column: form_state['sequence_column'],
      mappings: form_state.fetch('mapping', {}),
      submitter: form_state.fetch('submitter', {}),
      reference: form_state.fetch('reference', {}),
      features: form_state['features'],
      hold_date: form_state['hold_date'],
      new_species: form_state['new_species'].presence || 'unspecified'
    ).build

    @errors = result.errors
    @warnings = result.warnings
    if result.valid?
      File.binwrite(import_directory.join('annotation.ann'), result.annotation)
      File.binwrite(import_directory.join('sequences.fasta'), result.sequences)
      @count = csv.rows.length
    end
    render_validation(result.valid? ? :ok : :unprocessable_entity)
  rescue ArgumentError => e
    @errors, @warnings = [e.message], []
    render_validation(:unprocessable_entity)
  rescue Errno::ENOENT
    missing_csv_response()
  end

  def feature_template
    csv = @csv = load_csv
    form_state = @form_state = save_form_state
    content = DdbjMss::FeatureMappings.new(form_state['features'], csv.columns).csv_template(csv)
    send_data content, type: 'text/csv; charset=utf-8', disposition: :attachment, filename: 'feature_columns.csv'
  rescue ArgumentError => e
    @errors, @warnings = [e.message], []
    render_validation(:unprocessable_entity)
  rescue Errno::ENOENT
    missing_csv_response()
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

  def prepare_form
    @csv ||= load_csv
    @fields = DdbjMss::Catalog.source_fields
    @detected = detect_defaults
    path = import_directory.join('form_state.json')
    @form_state ||= path.file? ? JSON.parse(File.read(path)) : {}
  end

  def render_validation(status)
    prepare_form
    keys = params[:features].is_a?(ActionController::Parameters) ? params[:features].keys : nil
    @issues = DdbjMss::ValidationFeedback.new(csv: @csv, state: @form_state,
      feature_keys: request.format.json? ? keys : nil).call(@errors || [])
    if request.format.json?
      render json: { valid: @errors.blank?, issues: @issues,
        html: render_to_string(partial: 'feedback', formats: [:html]) }, status: status
    else
      render :show, status: status
    end
  end

  def missing_csv_response
    if request.format.json?
      @errors = ['CSVが見つかりません。入力内容は画面に保持しています。CSVを再アップロードしてください。']
      @issues = @errors.map { |message| { message: message } }
      @warnings = []
      render json: { valid: false, issues: @issues,
        html: render_to_string(partial: 'feedback', formats: [:html]) }, status: :conflict
    else
      redirect_to root_path, alert: 'CSVファイルを再アップロードしてください'
    end
  end

  # Cookieへ入力値を載せず、読み込んだCSVと同じセッション専用ディレクトリへ保存する。
  # 毎回置き換えるため、空欄・チェック解除・Feature削除も保持する。
  def save_form_state
    mappings = DdbjMss::Catalog.source_fields.to_h { |field| [field.key, %i[mode column value enabled]] }
    state = params.permit(
      :entry_column, :sequence_column, :hold_date, :new_species, :feature_kind,
      mapping: mappings,
      submitter: %i[ab_names contact email phone institute department country state city street zip],
      reference: %i[title ab_names status year journal volume start_page end_page]
    ).to_h
    state['features'] = feature_configs
    File.atomic_write(import_directory.join('form_state.json')) { |file| file.write(JSON.generate(state)) }
    state
  end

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
    # source_付きの明示的な列名も候補にする。任意項目の使用は自動で有効にしない。
    DdbjMss::Catalog.source_fields.each do |field|
      guessed[field.key] = ([field.key, "source_#{field.key}"] + guessed.fetch(field.key, [])).uniq
    end
    guessed.transform_values do |candidates|
      candidates.find { |c| @csv.columns.include?(c) } || ''
    end
  end
end
