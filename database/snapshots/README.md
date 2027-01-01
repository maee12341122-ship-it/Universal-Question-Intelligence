# UQI live recovery snapshot

**Snapshot date:** 2027-01-02  
**Source project:** `tvcxlktwbfcprbiyvink`  
**Purpose:** Reconstruct the current UQI schema and its 10,000 planned/preserved stage blueprint on a separate, clean Supabase-compatible PostgreSQL database.

## This is not a production migration

The live project has 32 applied migration records, while the repository previously tracked only the first 15 SQL files. The snapshot is a reviewed recovery baseline of the live objects as they existed on the export date. It does not recreate the historical migration sequence, and it must not be replayed against the existing production project.

The live schema contains 32 tables, 167 constraints, 42 non-constraint indexes, 50 application routines (including the 17 public RPC wrappers), 12 triggers and 3 enum types. All 32 private UQI tables have RLS enabled and intentionally no direct client policies. Access is through the authenticated public RPC facade.

## Restore order on a new Supabase project

The target must already have the Supabase-managed roles (`anon`, `authenticated`, `service_role`), schemas (especially `auth`), and `auth.users` table. Do not replace the target's managed Auth/Storage schemas with this snapshot.

1. Run [uqi-live-schema-2027-01-02.sql](uqi-live-schema-2027-01-02.sql).
2. Run [uqi-live-seed-catalog-2027-01-02.sql](uqi-live-seed-catalog-2027-01-02.sql).
3. Run the stage seed files in numeric order from `01` through `10`:
   - `uqi-live-seed-stages-01-2027-01-02.sql`
   - `uqi-live-seed-stages-02-2027-01-02.sql`
   - `uqi-live-seed-stages-03-2027-01-02.sql`
   - `uqi-live-seed-stages-04-2027-01-02.sql`
   - `uqi-live-seed-stages-05-2027-01-02.sql`
   - `uqi-live-seed-stages-06-2027-01-02.sql`
   - `uqi-live-seed-stages-07-2027-01-02.sql`
   - `uqi-live-seed-stages-08-2027-01-02.sql`
   - `uqi-live-seed-stages-09-2027-01-02.sql`
   - `uqi-live-seed-stages-10-2027-01-02.sql`

The seed files use `ON CONFLICT DO NOTHING` and preserve the current world/stage UUIDs, stage numbers, legacy status, engine mapping and difficulty distribution. The 10,000 rows are blueprint slots, not playable questions.

## Current seed contents

| Object | Rows |
|---|---:|
| Game catalog | 2 |
| Categories | 5 |
| Difficulty rubrics | 5 |
| Per-game engine catalog | 28 |
| Hint policies | 30 |
| Named worlds | 100 |
| Stage blueprint rows | 10,000 |
| Auth users / reviewer profiles | 0 / 0 |
| Questions / stage-question assignments | 0 / 0 |
| Approved questions / published stages | 0 / 0 |

No question answer keys, player records, reviewer identities, API keys, or private user data were present in the source tables at export time; no such rows are included.

## Validation

The `UQI Recovery Snapshot Validation` GitHub Actions workflow applies the schema and all seed files to a disposable PostgreSQL 17 service, then checks table counts, stage counts, constraints, RLS, and the anon/authenticated RPC boundaries. A green run is required before treating this snapshot as reproducible.

The workflow's local `auth.uid()` and `auth.users` stubs are only for schema validation. They are not a substitute for Supabase Auth on a real Supabase project.

## Remaining onboarding after restore

- Enable Anonymous Sign-Ins in Supabase Auth if the player apps will use anonymous UQI sessions.
- Create actual Auth reviewer users and grant only independently verified categories/expertise.
- Author real questions with evidence, hints and difficulty assessments.
- Require independent verification and qualified human approval before assigning questions and publishing any stage.
- Do not grant client-side XP/coins for UQI stages until a trusted server-to-server reward claim bridge is built.
