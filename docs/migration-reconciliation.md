# UQI migration reconciliation

**Audit date:** 2027-01-02  
**Live project:** `tvcxlktwbfcprbiyvink` (`ap-south-1`)

## Finding

The live Supabase migration history contains **32 applied migrations**. The GitHub repository currently contains **15 SQL migration files** under `database/migrations/`.

Files `001`–`014` correspond to the early foundation and security work. File `015_supporting_foreign_key_indexes.sql` records the newest index migration. The following **17 migrations are present in the live database history but do not currently have corresponding SQL files in this repository**:

- `uqi_stage_engine_diversity_and_live_guard`
- `uqi_player_stage_catalog_rpcs`
- `uqi_question_authoring_and_independent_review`
- `uqi_verifier_identity_and_child_qualification`
- `uqi_named_worlds_and_theme_catalog`
- `uqi_batch_question_authoring`
- `uqi_per_game_engine_catalog`
- `uqi_recursive_payload_sanitization_and_publish_guard`
- `uqi_reviewer_stage_assignment`
- `uqi_reviewer_assign_stage_by_number`
- `uqi_reviewer_publish_stage_by_number`
- `uqi_review_queue_evidence_and_assessment_details`
- `uqi_stage_question_type_compatibility`
- `uqi_engine_catalog_rls`
- `uqi_preserve_game_specific_legacy_world_layouts`
- `uqi_fix_stage_bundle_world_lookup`
- `uqi_world_stage_rpc_integer_argument`

The newest migration `uqi_foreign_key_supporting_indexes` is tracked as `015_supporting_foreign_key_indexes.sql` and is applied to the live project.

## Impact

The current live database is active and healthy. This is a **historical migration-source gap**, not an indication that the deployed database has lost those changes. A separate live recovery snapshot now reconstructs the current schema, permissions, routines, triggers, constraints, indexes, catalog data and all 10,000 stage-plan records on a clean PostgreSQL 17 instance.

The recovery validation workflow passed on 2027-01-02: [run #3](https://github.com/maee12341122-ship-it/Universal-Question-Intelligence/actions/runs/53209951183). The snapshot establishes a tested current baseline, but it does not reproduce the exact sequence or timestamps of the 17 missing historical migrations. Keep the chronological gap visible; do not pretend the snapshot is the missing history.

## Remaining migration-history work

1. Keep the tested recovery baseline in `database/snapshots/` and rerun its CI validation whenever the schema changes.
2. If the exact 17 historical SQL sources become available, add them under their original identifiers after review; do not guess their original contents from names.
3. Preserve the live migration history. Do not rewrite or delete already-applied migrations.
4. Consider adopting a documented baseline migration for future clean environments, while retaining the historical run list as an audit record.

## Current content readiness snapshot

At the time of this audit the live project had zero Auth users, zero reviewer profiles, zero game integration records, zero questions, zero stage-question assignments, zero approved questions, and zero published stages. The 10,000 stage rows are planning/legacy-preservation records, not 10,000 playable stages.

This note intentionally records the blocker rather than implying content or deployment readiness.
