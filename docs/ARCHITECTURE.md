# Architecture

A local Rails/ERB UI and a pure Ruby MSS builder. Each CSV row is one DDBJ entry, with no sequence deduplication. Output: headerless 5-column tab-separated annotation, MSS FASTA with // record terminators, and source-row manifest.

Workflow: CSV upload → encoding/header checks → local temp file → row preview → column/constant mapping to source qualifiers → COMMON SUBMITTER/REFERENCE and rRNA settings → Ruby validation → file export and warnings → manual official DDBJ validation.

No biological inference or silent corrections. Reject duplicate entry IDs, invalid DNA characters and missing required fields; preserve equal sequences. Current source Qualifier catalog is curated and incomplete. First version: rRNA or no feature, no CDS; user specifies partial status. Generated outputs are not officially validated.

Security: bind to 127.0.0.1. CSV remains locally under tmp/ddbj_mss_imports without automatic cleanup; never commit real research data.

Next: generate real Rails app at root; test GUI requests; verify official MSS acceptance; versioned Feature/Qualifier catalog; mapping-profile persistence; explicit column combinations; multiple features; CDS translation/strand/frame checks; cleanup policy. See ROADMAP.md.
