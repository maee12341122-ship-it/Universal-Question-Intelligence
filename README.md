# Universal Question Intelligence (UQI)

UQI is a **Flutter/Dart + Supabase** content and stage platform. It has no Node.js API and no Supabase Edge Functions.

## Connected games and stage targets

| Game | Code | Existing stages preserved | Target stages | Structure |
|---|---|---:|---:|---|
| عالم العبقري | `world_alabqari` | 1,000 | 5,000 | 50 worlds × 100 stages |
| العبقري الصغير | `little_genius` | 1,000 | 5,000 | 50 worlds × 100 stages |

The Supabase project currently contains 10,000 stage-plan records: 1,000 legacy-preserved slots and 4,000 planned slots per game. The 4,000 new slots are **not playable or published yet**; each must be filled with approved, non-duplicate, age-appropriate questions before the stage can be published. Legacy mapping follows each existing game: «عالم العبقري» keeps its first 20 worlds × 50 existing stages, then adds 50 new slots to those worlds and 30 new worlds × 100; «العبقري الصغير» keeps its 10 worlds × 100 existing stages, then adds 40 new worlds × 100. Each game has 50 named worlds and five world-difficulty tiers. «عالم العبقري» uses its 17 active LUGHZ puzzle engines; «العبقري الصغير» uses its 11 engines. Each game's engine sequence rotates without adjacent repeats. Existing player progress and game-specific coins/XP remain in each game's own database.

## Live Supabase project

- Project ref: `tvcxlktwbfcprbiyvink`
- Region: `ap-south-1`
- URL: `https://tvcxlktwbfcprbiyvink.supabase.co`
- Private schema: `uqi`
- Flutter package: `packages/flutter`
- Flutter Web admin: `apps/admin_flutter`

## Implemented database capabilities

- Shared question bank with evidence, answer, explanation, three progressive hints, difficulty and review records.
- Five difficulty levels with planned stage distribution across the 50 worlds.
- Child-safety metadata and a gate that rejects non-child-safe content for العبقري الصغير.
- Per-game stage plan, stage-question assignment and duplicate prevention within a game.
- Stage publication gate: all assigned questions must be approved and unexpired.
- Runtime safety: editing or unapproving a question unpublishes any stage that uses it.
- Authenticated Supabase RPCs return question text/options without answer keys, issue player-owned tickets, check answers in Postgres and return hints in order.
- Flutter player SDK and Flutter Web reviewer dashboard use only the Supabase publishable key and Auth session. No service-role key is shipped to clients.

## Flutter setup

Current stable Supabase Flutter package: `supabase_flutter: ^2.18.6` (Dart 3.9+).

```bash
cd packages/flutter
flutter pub get
flutter analyze
flutter test
```

Flutter Web admin:

```bash
cd apps/admin_flutter
flutter pub get
flutter test
flutter build web --release
```

Use the publishable key only. Never put a Supabase secret/service-role key inside Flutter, web assets or the Git repository.

## Authentication requirement

Game clients must have a UQI Auth session before calling player RPCs. The SDK can create an anonymous session; enable **Authentication → Sign In / Providers → Anonymous Sign-Ins** in the UQI Supabase project, or use a normal UQI Auth login. A game account in a different Supabase project is not automatically the same user as a UQI Auth account.

The reviewer dashboard uses email/password Supabase Auth and requires a qualified row in `uqi.reviewer_profiles`.

## Hint policy

Every approved question has up to three ordered hints: direction → narrowing clue → strong clue. Current policies are free for both games. UQI records the hint level; it does not debit the coin wallet belonging to either game. Do not switch a policy to game coins until the matching game's own Supabase transaction safely debits its wallet.

## Generation and trust

A generated question is not an approved question. Publication requires source evidence, answer/options validation, explanation, three hints, difficulty assessment, independent verification and human review. For العبقري الصغير, the question must be marked child/family appropriate, safety-approved and non-sensitive.

No AI provider key is embedded in Flutter. With the current no-Node/no-Edge-Function requirement, live AI generation is intentionally not enabled in the client. Content can be prepared in controlled batches, imported and reviewed, then published by database gates.

## Current integration status

Both game repositories now contain a separate UQI player screen and a game-specific persisted UQI Auth session. LUGHZ and Little Genius merge only UQI stages whose database status is `published`; their original bundled/local levels and account sessions remain on the existing paths. UQI answer tickets are checked by Postgres, hints are requested in order, and the current client integration records local completion without awarding game-specific XP/coins.

This is an additive integration path, not a migration of the old levels. The 1,000 original slots for each game remain preserved and the original local player progress is not rewritten. Since the live question bank is currently empty and no stage is published, the UQI screens are dormant until qualified reviewers approve real content. Specialized rendering for every engine payload, offline answer packs and a trusted cross-project reward-claim bridge remain future work; do not present those features as completed.

## Migration reproducibility status

The live project has 32 applied historical migrations and the repository still tracks 15 chronological migration files; 17 historical SQL files remain missing. A separately reviewed live recovery snapshot now captures the current schema and all 10,000 blueprint stage rows. GitHub Actions run [UQI Recovery Snapshot Validation](https://github.com/maee12341122-ship-it/Universal-Question-Intelligence/actions/runs/53209951183), which successfully restored the snapshot to clean PostgreSQL 17 and checked its counts and security boundaries. This makes the current baseline reproducible, but it does not recreate the exact historical migration sequence. See [migration reconciliation](docs/migration-reconciliation.md) and [snapshot restore instructions](database/snapshots/README.md).


## Child learning and question authoring

- See [the child-learning curriculum, hint ladder and stage difficulty map](docs/child-learning-curriculum-ar.md).
- The admin import runs a deterministic question-batch preflight before sending drafts to Supabase.
- A draft is not approved by passing client checks. Evidence inspection, qualified independent verification and separate human approval remain mandatory.


### Database child-safety gate

Migration \`database/migrations/016_child_safe_question_content_gate.sql\` enforces the age, safety, curriculum metadata and qualified child-safety reviewer requirements inside PostgreSQL for child-game content and stages.


### Legacy content audit

See [the Arabic read-only audit report](docs/legacy-content-audit-ar.md) for the existing Little Genius catalogue, the current 5,000-level World Genius/LUGHZ database, UQI mapping discrepancies, and security notes. No legacy player or level data was changed.
