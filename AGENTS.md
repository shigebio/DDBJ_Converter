# AGENTS.md — DDBJ_Converter

## Purpose
Develop a **local-only Ruby on Rails GUI** converting a UTF-8 CSV containing Sanger DNA sequences and metadata into files for DDBJ **Mass Submission System (MSS)**, designed for submissions exceeding 100 sequences. The first milestone supports rRNA (e.g. 16S/12S); do not enable CDS/cytb export until translation, frame, strand, genetic-code, and stop-codon validation are implemented.

**Current repository structure:** A conventional Rails 8.1.4 application is generated at repository root; the former overlay has been migrated without duplication. Read README.md, docs/ARCHITECTURE.md, and docs/ROADMAP.md before editing. Rails tests and local development boot have been verified in WSL/Docker; see docs/VALIDATION.md for exact scope. Native Windows and official DDBJ validation remain unverified.

## Scientific integrity requirements
- Never fabricate, infer, substitute, or silently correct sample metadata, taxon, collection location/date, sequence, strand, coding frame, or accession numbers. Report errors explicitly with source CSV row and field.
- Preserve one input row per entry and original order. Never deduplicate identical nucleotide sequences. Duplicate entry IDs are errors; equal sequences with distinct IDs generate warnings only.
- Separate `source` qualifiers from gene/feature qualifiers; requiredness depends on DDBJ/INSDC version and the chosen Feature. Optional qualifiers require explicit selection. The starter's curated catalog is not exhaustive.
- Retain source provenance: CSV row number, sample ID when present, entry ID, length and sequence digest. The current exporter uppercases nucleotides without changing their order or identity; document and test this.
- Generate MSS-compliant sequences and 5-column tab-separated annotation without a header, consistent entry IDs and correct record termination. Verify exporter behavior against DDBJ documentation and official validators before declaring submission-ready.
- Distinguish basic formatting validation from DDBJ authoritative validation. No validator success may be fabricated.
- Never commit real unpublished biological sequences, private sample metadata, credentials, or contact details. Fixtures must be synthetic. Do not transmit private data outside the local machine without explicit instruction.

## Technology and security
- Ruby on Rails, ERB/Hotwire, SQLite, and standard Ruby CSV where practical. Avoid React unless justified.
- Bind to `127.0.0.1`; this application is not reviewed for public hosting. Sanitize CSV and form inputs, limit upload sizes, escape HTML, guard temporary files, and avoid insecure file paths.
- Keep CSV parsing, biological rules, validation and MSS export as tested Ruby service objects (not embedded in controllers/views).
- UI should support mapping arbitrary CSV columns or user-provided constants to Qualifiers, opt-in optional fields, previews and reusable mapping profiles.

## Workflow
- Standalone tests: bundle exec ruby test/lib/builder_test.rb. Rails tests: bundle exec rails test. Autoload check: bundle exec rails zeitwerk:check.
- Windows bootstrap: ./bootstrap.ps1; Unix bootstrap: bash bootstrap.sh. Both prepare dependencies and SQLite at repository root; they no longer generate an application or another directory.
- Stage 0 is complete: rails new generated the root application, the overlay was migrated, and tests and local boot were verified. Keep the generated Rails structure and do not restore a duplicate overlay.
- Prefer small feature branches and PRs; include tests for every scientific conversion rule. Report missing test/runtime/validator access accurately.
- Next: extend Rails integration tests; official MSS validation; versioned Feature/Qualifier catalog; saved mapping profiles; explicit column-combination rules; CDS only after biological validation. See roadmap.

## Official references
- https://www.ddbj.nig.ac.jp/ddbj/mss.html
- https://www.ddbj.nig.ac.jp/ddbj/file-format.html
- https://www.ddbj.nig.ac.jp/ddbj/qualifiers.html
- https://www.insdc.org/submitting-standards/feature-table/
