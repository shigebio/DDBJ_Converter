require "test_helper"
require "tmpdir"
require "tempfile"
require "csv"
require "digest"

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
    get download_submission_path(filename: "manifest.tsv")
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

  test "101行を元の順序で検証し3種類の出力を保存できる" do
    upload(synthetic_csv(101))
    assert_redirected_to current_submission_path
    follow_redirect!
    assert_response :success
    assert_select "tbody tr", minimum: 5

    post export_submissions_path, params: export_options
    assert_response :success
    assert_select "h2", text: "生成完了：101 配列"
    assert_select "a[data-turbo=false]", count: 3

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

    get download_submission_path(filename: "manifest.tsv")
    assert_response :success
    manifest = CSV.parse(response.body, headers: true, col_sep: "\t")
    assert_equal 101, manifest.length
    assert_equal((2..102).map(&:to_s), manifest.map { |row| row["csv_row"] })
    assert_equal ["7"], manifest.map { |row| row["length"] }.uniq
    assert_equal [Digest::SHA256.hexdigest("ACGTRYN")], manifest.map { |row| row["sha256"] }.uniq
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

    post export_submissions_path, params: export_options.merge(feature: { type: "CDS" })
    assert_response :unprocessable_entity
    assert_select ".errors li", text: /CDSは未実装/
    %w[annotation.ann sequences.fasta manifest.tsv].each do |filename|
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
    other.get download_submission_path(filename: "manifest.tsv")
    other.assert_redirected_to root_path
  end

  test "許可していないファイルはダウンロードできない" do
    upload(synthetic_csv(1))
    get "/submissions/download/input.csv"
    assert_response :not_found
    get "/submissions/download/..%2Finput.csv"
    assert_response :not_found
  end

  private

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

  def upload(content)
    Tempfile.create(["ddbj-test", ".csv"]) do |file|
      file.binmode
      file.write(content)
      file.flush
      post submissions_path, params: {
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
      feature: { type: "rRNA", product: "16S ribosomal RNA", extent: "both" }
    }
  end
end
