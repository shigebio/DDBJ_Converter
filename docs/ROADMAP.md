# Codex development roadmap

Stage 0 — Generate a conventional Rails project using rails new and migrate rails_overlay into the repository root, avoiding source duplication. Preserve AGENTS.md and docs. Run Ruby tests, Rails tests, and boot server locally. Report anything not tested.

Stage 1 — Verify >=101 rows, original order, 5-column MSS annotation, COMMON metadata, rRNA coordinates and record separators. Run official DDBJ Validator/UME on generated synthetic examples, and document version, commands, results and failures. Add Rails integration tests.

Stage 2 — Versioned, documented INSDC/DDBJ Feature/Qualifier rules; required/optional distinction; opt-in optional fields; mapping arbitrary CSV columns/constants; reusable profiles storing only mapping information; user-approved combined-column expressions.

Stage 3 — Only add CDS after genetic code/strand/frame/stop-codon/translation checks. Add multiple Features, large-file handling, cleanup, accession mapping to sample IDs. Do not implement automatic DDBJ submission, invented metadata, or public hosting without review.
