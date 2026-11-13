require "test_helper"
require "tmpdir"
require "tempfile"
require "csv"

class SubmissionsTest < ActionDispatch::IntegrationTest
  setup do
    host! "localhost"
    @previous_import_root = Rails.configuration.x.ddbj_import_root
    @import_root = Pathname.new(Dir.mktmpdir("ddbj-test-", Rails.root.join("tmp")))
    Rails.configuration.x.ddbj_import_root = @import_root
  end

  teardown do
    Rails.configuration.x.ddbj_import_root = @previous_import_root
    FileUtils.remove_entry(@import_root) if @import_root&.directory?
  end

  test "日本語のアップロード画面が表示される" do
    get root_path
    assert_response :success
    assert_select "html[lang=ja]"
    assert_select "form[enctype='multipart/form-data']"
    assert_select "input[name=csv_file]"
  end

  test "アップロードなしでは設定と出力を表示できない" do
    get current_submission_path
    assert_redirected_to root_path
    post export_submissions_path
    assert_redirected_to root_path
    get download_submission_path(filename: "annotation.ann")
    assert_redirected_to root_path
  end

  test "ファイルなしや文字列のアップロードを拒否する" do
    [nil, "input.csv"].each do |value|
      post submissions_path, params: { csv_file: value }
      assert_response :unprocessable_entity
      assert_select "[role=alert]", text: /CSVファイルを指定/
    end
    assert_empty @import_root.children
  end

  test "不正なUTF-8とCSVを保存しない" do
    ["id,id\nA,B\n", "id,sequence\nA,\xFF\n".b, "id,sequence\nA,\"unterminated"].each do |content|
      upload(content)
      assert_response :unprocessable_entity
      assert_select "[role=alert]"
    end
    assert_empty @import_root.children
  end

  test "20MBを超えたアップロードを保存しない" do
    upload("x" * (SubmissionsController::MAX_UPLOAD_BYTES + 1))
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: /20 MB/
    assert_empty @import_root.children
  end

  test "プレビューではCSVのHTMLをエスケープする" do
    upload("entry_id,sequence,organism\nA,ACGT,<script>alert(1)</script>\n")
    assert_redirected_to current_submission_path
    follow_redirect!
    assert_response :success
    assert_select "table script", count: 0
    assert_includes response.body, "&lt;script&gt;"
    assert_select "form[action=?][data-turbo=false]", export_submissions_path
    assert_select "input[type=checkbox][checked]", count: 0
  end

  test "101行を元の順序で検証しANNとFASTAだけを保存できる" do
    upload(synthetic_csv(101))
    assert_redirected_to current_submission_path
    follow_redirect!
    assert_response :success
    assert_select "tbody tr", minimum: 5

    post export_submissions_path, params: export_options
    assert_response :success
    assert_select "h2", text: "生成完了：101 配列"
    assert_select "a[data-turbo=false]", count: 2

    get download_submission_path(filename: "sequences.fasta")
    assert_response :success
    assert_match(/attachment/, response.headers["Content-Disposition"])
    assert_equal((1..101).map { |n| format(">SEQ%03d\nACGTRYN\n//\n", n) }.join, response.body)

    get download_submission_path(filename: "annotation.ann")
    assert_response :success
    annotation = response.body
    assert annotation.lines.all? { |line| line.chomp.split("\t", -1).length == 5 }
    assert annotation.start_with?("COMMON\tSUBMITTER\t")
    assert_includes annotation, "\tREFERENCE\t\ttitle\tSynthetic rRNA test"
    assert_equal((1..101).map { |n| format("SEQ%03d", n) }, annotation.scan(/^(SEQ\d+)\tsource/).flatten)
    assert_equal 101, annotation.scan(/\trRNA\t<1\.\.>7\tproduct\t16S ribosomal RNA/).length
    refute_includes annotation, "\tisolate\t"

    assert_empty @import_root.glob('**/manifest.tsv')
    # 旧バージョンのファイルが残っていてもダウンロードさせない。
    File.write(@import_root.children.first.join('manifest.tsv'), 'legacy output')
    get '/submissions/download/manifest.tsv'
    assert_response :not_found
  end

  test "行のエラーを表示して部分出力しない" do
    upload(synthetic_csv(2).sub("SEQ002,acgtryn", "SEQ002,AC-GT"))
    post export_submissions_path, params: export_options
    assert_response :unprocessable_entity
    assert_select ".errors li", text: /CSV 3行.*SEQ002.*IUPAC/
    get download_submission_path(filename: "sequences.fasta")
    assert_response :not_found
  end

  test "失敗した再生成で前回の出力を保存させない" do
    upload(synthetic_csv(1))
    post export_submissions_path, params: export_options
    assert_response :success

    post export_submissions_path, params: export_options.merge(features: { '0' => { type: 'INVALID_FEATURE' } })
    assert_response :unprocessable_entity
    assert_select ".errors li", text: /対応するFeature/
    %w[annotation.ann sequences.fasta].each do |filename|
      get download_submission_path(filename: filename)
      assert_response :not_found
    end
  end

  test "別セッションから保存データへアクセスできない" do
    upload(synthetic_csv(1))
    post export_submissions_path, params: export_options
    assert_response :success
    other = open_session
    other.host! "localhost"
    other.get download_submission_path(filename: "annotation.ann")
    other.assert_redirected_to root_path
  end

  test "許可していないファイルはダウンロードできない" do
    upload(synthetic_csv(1))
    get "/submissions/download/input.csv"
    assert_response :not_found
    get "/submissions/download/..%2Finput.csv"
    assert_response :not_found
  end


  test "入力欄のホバー説明とキーボードで開ける説明が対応する" do
    upload(synthetic_csv(1))
    follow_redirect!
    assert_response :success
    controls = css_select('input:not([type=hidden]):not([type=submit]), select').reject { |node| node.ancestors('template').any? }
    assert controls.length > 40
    controls.each do |control|
      assert control['title'].present?, control['name']
      described_by = control['aria-describedby']
      assert described_by.present?, control['name']
      assert_select "details[id=?] summary", described_by, text: '入力例・注意点'
    end
    assert_select 'select[name=?] option[selected]', 'mapping[organelle][value]' do |nodes|
      assert_equal '', nodes.first['value']
    end
    assert_select 'input[name=hold_date][title*="12月29日"]'
    assert_select 'input[name=?][title*="カンマ直後"]', 'submitter[ab_names]'
  end

  test "採集日エラーにCSV行番号と対応元の列を表示してダウンロードを拒否する" do
    upload(synthetic_csv(1).sub('2026-01-01', '45553'))
    post export_submissions_path, params: export_options
    assert_response :unprocessable_entity
    assert_select '.errors li', text: /CSV 2行.*collection_date.*Excel.*CSV列 collection_date/
    get download_submission_path(filename: 'annotation.ann')
    assert_response :not_found
  end

  test "COMMONの著者略記を検証する" do
    upload(synthetic_csv(1))
    options = export_options
    options[:submitter][:ab_names] = 'Example, T.'
    post export_submissions_path, params: options
    assert_response :unprocessable_entity
    assert_select '.errors li', text: /SUBMITTER ab_name.*カンマ直後/
  end

  test "公開予定日をCOMMONの第5列へ出力して休業日を拒否する" do
    travel_to Time.new(2026, 10, 28, 12, 0, 0, '+09:00') do
      upload(synthetic_csv(1))
      post export_submissions_path, params: export_options.merge(hold_date: '20271115')
      assert_response :success
      get download_submission_path(filename: 'annotation.ann')
      assert_response :success
      assert_includes response.body, "\tDATE\t\thold_date\t20271115\n"
      assert response.body.index("\tDATE\t") < response.body.index("SEQ001\tsource\t")
      assert response.body.lines.all? { |line| line.chomp.split("\t", -1).length == 5 }

      post export_submissions_path, params: export_options.merge(hold_date: '20270101')
      assert_response :unprocessable_entity
      assert_select '.errors li', text: /hold_date.*休業期間/
      get download_submission_path(filename: 'annotation.ann')
      assert_response :not_found
    end
  end

  test "新種提唱予定の明示によってsp末尾の検証が変わる" do
    upload(synthetic_csv(1).sub('Synthetic organism', 'Examplegenus sp.'))
    post export_submissions_path, params: export_options.merge(new_species: 'yes')
    assert_response :unprocessable_entity
    assert_select '.errors li', text: /CSV 2行.*organism.*識別子/
    post export_submissions_path, params: export_options.merge(new_species: 'no')
    assert_response :success
    get download_submission_path(filename: 'annotation.ann')
    assert_includes response.body, "organism\tExamplegenus sp.\n"
  end

  test "CSVのcountry列を明示的にgeo_loc_nameへ対応付ける" do
    upload(synthetic_csv(1).sub('geo_loc_name', 'country'))
    follow_redirect!
    assert_select '[role=status]', text: /country.*geo_loc_name/
    options = export_options
    options[:mapping][:geo_loc_name][:column] = 'country'
    post export_submissions_path, params: options
    assert_response :success
    get download_submission_path(filename: 'annotation.ann')
    assert_includes response.body, "\tgeo_loc_name\tJapan: synthetic location\n"
    assert_equal 1, response.body.scan("\tcountry\tJapan\n").length
  end

  test "日本語や記号を含むCSVヘッダーを全プルダウンへ反映し選択した列から変換できる" do
    headers = ['試料番号', '塩基配列', '学名', '採取日', '採取地', '備考, & <確認>']
    content = "\uFEFF" + CSV.generate do |csv|
      csv << headers
      csv << ['JP001', 'acgtryn', 'Synthetic organism', '2026-01-01', 'Japan: synthetic location', 'test']
    end
    upload(content)
    follow_redirect!
    assert_response :success
    selectors = css_select('select').select do |node|
      node.ancestors('template').empty? && (%w[entry_column sequence_column].include?(node['name']) || node['name'].end_with?('[column]'))
    end
    assert_equal DdbjMss::Catalog.source_fields.length + 2, selectors.length
    selectors.each do |select|
      assert_equal [''] + headers, select.css('option').map { |option| option['value'] }
      assert_equal headers, select.css('option').drop(1).map(&:text)
    end
    assert_select 'input[name=entry_column], input[name=sequence_column]', count: 0
    assert_select 'select 確認', count: 0
    assert_includes response.body, '備考, &amp; &lt;確認&gt;'

    options = export_options
    options[:entry_column] = '試料番号'
    options[:sequence_column] = '塩基配列'
    options[:mapping][:organism][:column] = '学名'
    options[:mapping][:collection_date][:column] = '採取日'
    options[:mapping][:geo_loc_name][:column] = '採取地'
    post export_submissions_path, params: options
    assert_response :success
    get download_submission_path(filename: 'annotation.ann')
    assert_response :success
    assert_includes response.body, "JP001\tsource\t1..7\torganism\tSynthetic organism"
    get download_submission_path(filename: 'sequences.fasta')
    assert_equal ">JP001\nACGTRYN\n//\n", response.body

    upload("new_id,new_sequence\nNEW001,ACGT\n")
    follow_redirect!
    assert_select 'select[name=entry_column] option' do |options|
      assert_equal ['', 'new_id', 'new_sequence'], options.map { |option| option['value'] }
    end
  end

  test "Feature別の候補と必須表示を用意して初期状態では何も追加しない" do
    upload(synthetic_csv(1))
    follow_redirect!
    assert_select 'select[name=feature_kind] option', count: DdbjMss::FeatureCatalog.features.length + 1
    assert_select '[data-features-target=list] fieldset', count: 0
    assert_select 'template[data-kind=CDS] [data-feature-field=codon_start] input[type=checkbox]'
    assert_select 'template[data-kind=CDS] [data-feature-field=codon_start] input[value="1"][checked]', count: 0
    assert_select 'template[data-kind=misc_binding] [data-feature-field=bound_moiety] strong', text: '必須'
    assert_select 'template[data-kind=exon] [data-feature-field=number]'
    assert_select 'button[formaction=?][formnovalidate]', feature_template_submissions_path
  end

  test "Featureの空列を追加するCSVは元データを保持し共通情報を要求しない" do
    upload(synthetic_csv(1))
    post feature_template_submissions_path, params: {
      features: { '3' => { type: 'CDS', location: { mode: 'column', column: '' },
        qualifiers: { codon_start: { enabled: '1', mode: 'column', column: '' } } } }
    }
    assert_response :success
    assert_match(/attachment/, response.headers['Content-Disposition'])
    csv = DdbjMss::CsvInput.new(response.body)
    assert_equal %w[entry_id sequence organism collection_date geo_loc_name isolate CDS_1_location CDS_1_codon_start], csv.columns
    assert_equal 'acgtryn', csv.rows.first['sequence']
    assert_equal '', csv.rows.first['CDS_1_codon_start']
  end

  test "同じCDSを複数対応付けてもcodon_startを検査補正せず出力する" do
    upload(synthetic_csv(1))
    options = export_options
    options[:features] = {
      '0' => { type: 'CDS', location: { mode: 'constant', value: '<1..>7' },
               qualifiers: { codon_start: { enabled: '1', mode: 'constant', value: ' 4 ' } } },
      '9' => { type: 'CDS', location: { mode: 'constant', value: 'complement(2..7)' },
               qualifiers: { codon_start: { enabled: '1', mode: 'constant', value: 'unchecked' } } }
    }
    post export_submissions_path, params: options
    assert_response :success
    get download_submission_path(filename: 'annotation.ann')
    assert_includes response.body, "\tCDS\t<1..>7\tcodon_start\t 4 \n"
    assert_includes response.body, "\tCDS\tcomplement(2..7)\tcodon_start\tunchecked\n"
    assert_equal 2, response.body.scan("\tCDS\t").length
  end

  test "古いFeatureフォームを黙って無視しない" do
    upload(synthetic_csv(1))
    post export_submissions_path, params: export_options.except(:features).merge(feature: { type: 'rRNA' })
    assert_response :unprocessable_entity
    assert_select '.errors li', text: /設定画面が更新/
  end

  test "CSV列追加の別送信先でもフォームのCSRFトークンが有効" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    get root_path
    upload(synthetic_csv(1), authenticity_token: css_select('input[name=authenticity_token]').first['value'])
    follow_redirect!
    token = css_select('input[name=authenticity_token]').first['value']
    post feature_template_submissions_path, params: {
      authenticity_token: token,
      features: { '0' => { type: 'CDS', location: { mode: 'column', column: '' },
        qualifiers: { codon_start: { enabled: '1', mode: 'column', column: '' } } } }
    }
    assert_response :success
    assert_match(/attachment/, response.headers['Content-Disposition'])
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  test "エラー応答の同じフォームで入力と複数Featureを復元して再送信できる" do
    upload(synthetic_csv(1))
    options = export_options
    options[:submitter][:ab_names] = 'Example, T.'
    options[:submitter][:department] = 'Synthetic Department'
    options[:reference][:title] = 'Synthetic <script>alert(1)</script> title'
    options[:reference][:status] = 'In press'
    options[:reference][:journal] = 'Example Journal'
    options[:reference][:year] = '2026'
    options[:hold_date] = '20301115'
    options[:new_species] = 'no'
    options[:feature_kind] = 'exon'
    options[:mapping][:isolate] = { mode: 'column', column: 'isolate', enabled: '1', value: '' }
    note = 'Synthetic note ' * 800
    options[:features] = {
      '4' => { type: 'CDS', location: { mode: 'constant', value: '<1..>7', column: '' },
               qualifiers: { codon_start: { enabled: '1', mode: 'constant', value: '2', column: '' },
                             note: { enabled: '1', mode: 'constant', value: note, column: '' } } },
      '9' => { type: 'CDS', location: { mode: 'column', column: 'isolate', value: '' },
               qualifiers: { gene: { enabled: '1', mode: 'constant', value: 'TEST', column: '' } } }
    }
    post export_submissions_path, params: options
    assert_response :unprocessable_entity
    assert_select '[data-features-target=list] fieldset[data-feature-kind=CDS]', count: 2
    assert_select '[data-features-target=list] fieldset[data-feature-index="0"]', count: 1
    assert_select '[data-features-target=list] fieldset[data-feature-index="1"]', count: 1
    expected = JSON.parse(options.to_json)
    expected['features'] = expected['features'].values.each_with_index.to_h { |config, index| [index.to_s, config] }
    assert_form_subset(expected, rendered_form_values)
    assert_select 'form script', count: 0
    assert_includes response.body, '&lt;script&gt;'

    # 表示された値を再送信し、修正した箇所以外は変わらない。
    corrected = rendered_form_values
    corrected['submitter']['ab_names'] = 'Example,T.'
    corrected['reference']['title'] = 'Synthetic corrected title'
    post export_submissions_path, params: corrected
    assert_response :success
    get download_submission_path(filename: 'annotation.ann')
    assert_response :success
    assert_includes response.body, "\tcodon_start\t2\n"
    assert_includes response.body, "\tnote\t#{note}\n"
    assert_equal 2, response.body.scan("\tCDS\t").length

    get '/submissions/download/form_state.json'
    assert_response :not_found
  end

  test "空欄とチェック解除とFeature削除が前回の設定へ戻らない" do
    upload(synthetic_csv(1))
    options = export_options
    options[:mapping][:isolate] = { mode: 'column', column: 'isolate', enabled: '1' }
    options[:submitter][:department] = 'Example'
    post export_submissions_path, params: options
    assert_response :success
    options.delete(:features)
    options[:entry_column] = ''
    options[:mapping][:isolate].delete(:enabled)
    options[:mapping][:mol_type] = { mode: 'constant', value: '' }
    options[:submitter][:department] = ''
    post export_submissions_path, params: options
    assert_response :unprocessable_entity
    get current_submission_path
    actual = rendered_form_values
    assert_equal '', actual['entry_column']
    assert_equal '', actual.dig('mapping', 'mol_type', 'value')
    assert_equal '', actual.dig('submitter', 'department')
    assert_nil actual.dig('mapping', 'isolate', 'enabled')
    assert_nil actual['features']
    assert_select '[data-features-target=list] fieldset', count: 0
  end

  test "フォームの保存はCSVとセッションごとに分離する" do
    upload(synthetic_csv(1))
    post export_submissions_path, params: export_options
    other = open_session
    other.host! 'localhost'
    other.get current_submission_path
    other.assert_redirected_to root_path

    upload(synthetic_csv(1))
    follow_redirect!
    assert_response :success
    assert_select 'input[name=?]', 'submitter[contact]' do |inputs|
      assert inputs.first['value'].blank?
    end
    assert_select '[data-features-target=list] fieldset', count: 0
  end

  test "Feature用CSV保存のエラー後も共通情報と列設定を復元する" do
    upload(synthetic_csv(1))
    options = export_options.except(:features)
    options[:reference][:title] = 'Keep this draft'
    post feature_template_submissions_path, params: options
    assert_response :unprocessable_entity
    get current_submission_path
    assert_form_subset(JSON.parse(options.to_json), rendered_form_values)
  end

  test "スラッシュ日付と定義文と電話番号を出力しフォームにも保持する" do
    upload(synthetic_csv(1).sub('2026-01-01', '2024/9/18'))
    follow_redirect!
    assert_select 'input[name=?]', 'submitter[phone]'
    assert_select 'input[name=?]', 'mapping[ff_definition][enabled]'
    options = export_options
    options[:submitter][:phone] = '81-00-0000-0000'
    options[:mapping][:ff_definition] = { enabled: '1', mode: 'constant', value: '@@[organism]@@ synthetic DNA' }
    post export_submissions_path, params: options
    assert_response :success
    assert_includes response.body, '2024/9/18 を 2024-09-18 に整形'
    get download_submission_path(filename: 'annotation.ann')
    assert_includes response.body, "\tcollection_date\t2024-09-18\n"
    assert_includes response.body, "\tff_definition\t@@[organism]@@ synthetic DNA\n"
    assert_includes response.body, "\tphone\t81-00-0000-0000\n"
    get current_submission_path
    assert_form_subset(JSON.parse(options.to_json), rendered_form_values)
  end

  test "source付きの列を正しく検出してorganelleの使用は利用者が選択する" do
    upload("entry_id,sequence,source_organism,source_collection_date,source_geo_loc_name,source_mol_type,source_organelle\nA001,A,Synthetic organism,2024/9/18,Japan,genomic DNA,mitochondrion\n")
    follow_redirect!
    values = rendered_form_values
    %w[organism collection_date geo_loc_name mol_type organelle].each do |key|
      assert_equal "source_#{key}", values.dig('mapping', key, 'column')
      assert_equal 'column', values.dig('mapping', key, 'mode')
    end
    assert_nil values.dig('mapping', 'organelle', 'enabled')
    assert_select 'select[name=?] option[value=mitochondrion]', 'mapping[organelle][value]'
    assert_select 'select[name=?] option', 'mapping[organelle][value]', count: DdbjMss::ValidationRules::ORGANELLES.length + 1
  end

  test "organelleを出力しない固定値と保存済みの不正値を保持する" do
    upload(synthetic_csv(1))
    options = export_options
    options[:mapping][:organelle] = { enabled: '1', mode: 'constant', value: '' }
    post export_submissions_path, params: options
    assert_response :success
    get download_submission_path(filename: 'annotation.ann')
    refute_includes response.body, "\torganelle\t"
    options[:mapping][:organelle][:value] = '<script>wrong</script>'
    post export_submissions_path, params: options
    assert_response :unprocessable_entity
    get current_submission_path
    assert_equal '<script>wrong</script>', rendered_form_values.dig('mapping', 'organelle', 'value')
    assert_equal 'constant', rendered_form_values.dig('mapping', 'organelle', 'mode')
    assert_select 'select[name=?] script', 'mapping[organelle][value]', count: 0
  end

  test "同画面のフォームに非同期送信と結果領域がある" do
    upload(synthetic_csv(1))
    follow_redirect!
    assert_select 'form[data-controller~=validation][data-action*="submit->validation#submit"]'
    assert_select '[data-validation-target=result][aria-live=polite]'
  end

  test "同画面のHTML応答でも入力を復元して修正できる" do
    upload(synthetic_csv(1))
    options = export_options
    options[:submitter][:ab_names] = 'Example, T.'
    post export_submissions_path, params: options
    assert_response :unprocessable_entity
    assert_select 'form[action=?]', export_submissions_path
    assert_equal 'Example, T.', rendered_form_values.dig('submitter', 'ab_names')
    assert_select '[data-validation-target=result] .errors'
  end

  test "同画面のJSONエラーは入力欄と値を示しフォームを置き換えない" do
    upload(synthetic_csv(1))
    options = export_options
    options[:submitter][:ab_names] = 'Example, T.'
    post export_submissions_path, params: options, headers: { 'Accept' => 'application/json' }
    assert_response :unprocessable_entity
    assert_equal 'application/json', response.media_type
    body = response.parsed_body
    refute body['valid']
    issue = body.fetch('issues').find { |item| item['target'] == 'submitter[ab_names]' }
    assert issue
    assert_equal 'Example, T.', issue['value']
    assert_nil issue['csv_row']
    assert_includes body['html'], 'data-field-name="submitter[ab_names]"'
    refute_includes body['html'], '<form'
    assert_nil response.headers['Location']
  end

  test "同画面のCSVエラーは行ID項目と元の値を返す" do
    upload(synthetic_csv(1).sub('2026-01-01', '2024/6/31'))
    post export_submissions_path, params: export_options, headers: { 'Accept' => 'application/json' }
    assert_response :unprocessable_entity
    assert_equal 'application/json', response.media_type
    issue = response.parsed_body.fetch('issues').find { |item| item['field'] == 'collection_date' }
    assert_equal 2, issue['csv_row']
    assert_equal 'SEQ001', issue['entry_id']
    assert_equal '2024/6/31', issue['value']
    assert_equal 'collection_date', issue['column']
    assert_equal 'mapping[collection_date][column]', issue['target']
  end

  test "同画面のFeatureエラーは削除後の飛び番にも対応する" do
    upload(synthetic_csv(1))
    options = export_options
    options[:features] = {
      '4' => options[:features]['0'],
      '9' => { type: 'misc_binding', location: { mode: 'constant', value: '1..7' },
        qualifiers: { bound_moiety: { mode: 'column', column: '' } } }
    }
    post export_submissions_path, params: options, headers: { 'Accept' => 'application/json' }
    assert_response :unprocessable_entity
    assert_equal 'application/json', response.media_type
    assert response.parsed_body.fetch('issues').any? { |item| item['target'] == 'features[9][qualifiers][bound_moiety][column]' }
  end

  test "同画面で警告だけなら生成し再検証のエラーでは旧出力を無効化する" do
    upload(synthetic_csv(2))
    post export_submissions_path, params: export_options, headers: { 'Accept' => 'application/json' }
    assert_response :success
    assert_equal 'application/json', response.media_type
    body = response.parsed_body
    assert body['valid']
    assert_empty body['issues']
    assert_includes body['html'], '自動統合はしません'
    doc = Nokogiri::HTML.fragment(body['html'])
    assert_equal 2, doc.css('a[download]').length
    options = export_options
    options[:mapping][:organelle] = { enabled: '1', mode: 'constant', value: '<script>bad</script>' }
    post export_submissions_path, params: options, headers: { 'Accept' => 'application/json' }
    assert_response :unprocessable_entity
    refute_includes response.parsed_body['html'], '<script>'
    assert_empty Nokogiri::HTML.fragment(response.parsed_body['html']).css('a[download]')
    get download_submission_path(filename: 'annotation.ann')
    assert_response :not_found
    options[:mapping][:organelle][:value] = ''
    post export_submissions_path, params: options, headers: { 'Accept' => 'application/json' }
    assert_response :success
    assert response.parsed_body['valid']
  end

  test "同画面でFeature用CSVの失敗とセッション切れを表示できる" do
    upload(synthetic_csv(1))
    post feature_template_submissions_path, params: export_options.except(:features), headers: { 'Accept' => 'application/json' }
    assert_response :unprocessable_entity
    assert_equal 'application/json', response.media_type
    assert_includes response.parsed_body['html'], 'Feature'
    other = open_session
    other.host! 'localhost'
    other.post export_submissions_path, headers: { 'Accept' => 'application/json' }
    other.assert_response :conflict
    assert_nil other.response.headers['Location']
    assert_includes other.response.parsed_body['html'], '再アップロード'
  end

  test "同画面で空欄の必須項目をそれぞれ該当欄へ案内する" do
    upload(synthetic_csv(1))
    options = export_options
    options[:submitter][:contact] = ''
    options[:submitter][:email] = ''
    options[:reference][:title] = ''
    post export_submissions_path, params: options, headers: { 'Accept' => 'application/json' }
    assert_response :unprocessable_entity
    targets = response.parsed_body.fetch('issues').map { |issue| issue['target'] }
    %w[submitter[contact] submitter[email] reference[title]].each { |name| assert_includes targets, name }
  end

  test "同画面のJSON送信にもCSRF保護を適用しFeature用CSVを保存できる" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    get root_path
    upload(synthetic_csv(1), authenticity_token: css_select('input[name=authenticity_token]').first['value'])
    follow_redirect!
    assert_select 'form[novalidate]'
    token = css_select('input[name=authenticity_token]').first['value']
    post export_submissions_path, params: export_options, headers: { 'Accept' => 'application/json' }
    assert_response :unprocessable_entity
    post export_submissions_path, params: export_options.merge(authenticity_token: token), headers: { 'Accept' => 'application/json' }
    assert_response :success
    assert response.parsed_body['valid']
    post feature_template_submissions_path, params: export_options.merge(authenticity_token: token), headers: { 'Accept' => 'application/json' }
    assert_response :success
    assert_equal 'text/csv', response.media_type
    assert_match(/attachment/, response.headers['Content-Disposition'])
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  private

  # template内の未追加Featureを除き、ブラウザーが送信する値を組み立てる。
  def rendered_form_values
    pairs = css_select('form input, form select').filter_map do |node|
      next if node.ancestors('template').any? || node['name'].blank?
      next if %w[submit file].include?(node['type'])
      next if node['type'] == 'checkbox' && !node.key?('checked')
      value = if node.name == 'select'
        (node.at_css('option[selected]') || node.at_css('option'))&.[]('value').to_s
      else
        node['value'].to_s
      end
      [node['name'], value]
    end
    Rack::Utils.parse_nested_query(URI.encode_www_form(pairs))
  end

  def assert_form_subset(expected, actual)
    expected.each do |key, value|
      assert actual.key?(key), "Missing form field: #{key}"
      value.is_a?(Hash) ? assert_form_subset(value, actual.fetch(key)) : assert_equal(value, actual[key], key)
    end
  end

  # 配列・メタデータ・連絡先はすべて検証用の架空データ。
  def synthetic_csv(count)
    CSV.generate do |csv|
      csv << %w[entry_id sequence organism collection_date geo_loc_name isolate]
      count.times do |index|
        csv << [format("SEQ%03d", index + 1), "acgtryn", "Synthetic organism",
                "2026-01-01", "Japan: synthetic location", "SAMPLE#{index + 1}"]
      end
    end
  end

  def upload(content, authenticity_token: nil)
    Tempfile.create(["ddbj-test", ".csv"]) do |file|
      file.binmode
      file.write(content)
      file.flush
      post submissions_path, params: {
        authenticity_token: authenticity_token,
        csv_file: Rack::Test::UploadedFile.new(file.path, "text/csv")
      }
    end
  end

  def export_options
    {
      entry_column: "entry_id", sequence_column: "sequence",
      mapping: {
        organism: { mode: "column", column: "organism" },
        mol_type: { mode: "constant", value: "genomic DNA" },
        collection_date: { mode: "column", column: "collection_date" },
        geo_loc_name: { mode: "column", column: "geo_loc_name" }
      },
      submitter: {
        ab_names: "Example,T.", contact: "Synthetic Example", email: "test@example.invalid",
        institute: "Synthetic Institution", country: "Japan"
      },
      reference: { title: "Synthetic rRNA test", ab_names: "Example,T.", status: "Unpublished" },
      features: { "0" => { type: "rRNA", location: { mode: "constant", value: "<1..>7" }, qualifiers: { product: { enabled: "1", mode: "constant", value: "16S ribosomal RNA" } } } }
    }
  end
end
