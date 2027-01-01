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

## Current integration boundary

UQI's database and Flutter client/dashboard are in place. The existing game repositories have not yet been modified by this change. Integration into the actual game screens, migration of their local 1,000-stage content, offline pack/cache and player-specific progress mapping require reviewing each game's source and its own Supabase schema. The old 1,000 stages are preserved and never overwritten by the UQI plan.

## Migration reproducibility status

The live Supabase project currently has 32 applied migrations, while this repository tracks 15 SQL files. Seventeen applied migration definitions are not yet mirrored into the repository. The live project remains active, but a clean rebuild from this repository alone is not yet reproducible. See [migration reconciliation](docs/migration-reconciliation.md) before attempting a fresh database deployment.
