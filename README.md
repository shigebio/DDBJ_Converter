# DDBJ_Converter

Local Ruby on Rails GUI starter for converting a UTF-8 CSV of Sanger DNA sequences and sample metadata to DDBJ Mass Submission System (MSS) files (100+ records).

**Status: Rails overlay starter, NOT a generated/runnable Rails application.** First generate a real Rails application and merge the overlay. The Rails GUI and DDBJ Validator have not yet been tested.

Requirements: Ruby 3.2+, Rails 8.1.4, SQLite3. CSV must be UTF-8, header row present, one row per sequence (20 MB upload limit).

## Windows setup

~~~powershell
gem install rails -v 8.1.4
.\bootstrap.ps1
cd ddbj_mss_builder
ruby test/lib/builder_test.rb
ruby bin/rails server -b 127.0.0.1
~~~

Open http://127.0.0.1:3000. On Linux/macOS, run ./bootstrap.sh instead. Standalone Ruby core test: `ruby rails_overlay/test/lib/builder_test.rb`.

The bootstrap creates a new ddbj_mss_builder/ Rails project and copies rails_overlay/ into it; the target must not already exist. Codex should migrate the app to the repository root, following AGENTS.md and docs/ROADMAP.md.

Features: CSV preview, entry/sequence column selection; required and opt-in source qualifiers mapped from columns or constants; rRNA product/extent; COMMON SUBMITTER/REFERENCE; 5-column annotation.ann, sequences.fasta with // terminators, manifest.tsv; preservation of equal sequences with distinct entry IDs; no invented metadata.

**Generated output is NOT submission-ready.** Verify with official DDBJ Validator/UME and inspect biological coordinates and metadata. CDS/cytb are not implemented. Example sequences are synthetic, not submission data. Uploaded files stay in the local tmp/ddbj_mss_imports directory, without automatic cleanup. The application makes no DDBJ submission and sends no sample data externally.

References:
- https://www.ddbj.nig.ac.jp/ddbj/mss.html
- https://www.ddbj.nig.ac.jp/ddbj/file-format.html
- https://www.ddbj.nig.ac.jp/ddbj/qualifiers.html
- https://www.insdc.org/submitting-standards/feature-table/
