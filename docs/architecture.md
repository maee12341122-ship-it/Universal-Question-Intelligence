# UQI architecture: Flutter/Dart + Supabase only

## Components

- **Player clients:** Flutter/Dart packages embedded in عالم العبقري and العبقري الصغير.
- **Admin:** Flutter Web reviewer console.
- **Database:** one dedicated Supabase project. Question and game-stage tables live in the private `uqi` schema.
- **Client gateway:** public Postgres RPC functions with `SECURITY INVOKER`; their private implementations live in `uqi` and validate `auth.uid()`.
- **No Node.js, no Express API and no Edge Functions.** Supabase Postgres functions provide answer checking, stage issuance, hint sequencing and review gates.

## Game/data separation

UQI owns reusable question content, sources, review state, difficulty rubrics, stage blueprints and aggregated stage attempts. Each game continues to own its players, account identity, progress, XP, coins, purchases, ads and local cache. UQI does not rewrite the old 1,000-stage progress records.

## Stage structure

Each game is planned as 50 worlds with 100 stages each. Stage numbers 1–1,000 are flagged `legacy_preserved`; 1,001–5,000 are `planned`. The `world_id` mapping preserves each app's current layout rather than assuming identical world sizes: «عالم العبقري» has 20 existing worlds with 50 legacy stages each and fills slots 51–100 in those worlds before opening worlds 21–50; «العبقري الصغير» has 10 existing worlds with 100 legacy stages each and opens worlds 11–50 for the new stages. `stage_number` is the stable global UQI stage key; `stage_in_world` is the displayed position. A planned stage is not delivered to players until it has the required approved question assignments and passes `uqi.publish_game_stage`.

Question reuse is prevented inside the same game. A question assigned to a stage must be approved, in the stage language, unexpired and compatible with the game's audience. The child game accepts only `children` or `family` content with safety status `approved` and `is_sensitive=false`.

## Difficulty progression

Five difficulty levels are stored in `uqi.difficulty_rubrics`. New planned stages are distributed across five world tiers with changing target difficulty proportions. Engine rotation is per game: `world_alabqari` uses 17 active LUGHZ engines, while `little_genius` uses 11 engines. The rotation is deterministic and has no adjacent repeats. This is a stage target, not a substitute for question-level assessment. The question must still pass the independent rubric and observed performance calibration.

Player adaptation remains in each game. The shared Dart helper evaluates a five-answer window, increases one level at 80%+ correctness and reduces one level at 40% or lower (or three consecutive misses). It never jumps several levels after one streak.

## Gameplay RPC flow

1. Flutter ensures a UQI Auth session (normal or anonymous).
2. `uqi_get_stage_bundle(game_code, stage_number, language)` returns only a published stage, question text, option text and a player-owned ticket. It never returns the canonical answer.
3. `uqi_get_question_hint(ticket_id, hint_order)` returns the next hint only, in sequence.
4. `uqi_submit_stage_answer(ticket_id, answer/option_order)` checks the answer inside Postgres, records attempts and returns the result.
5. A changed, expired, unsafe or no-longer-approved question automatically moves any dependent published stage back to review.

Public RPC entry points are invoker functions. Privileged implementations are kept in the unexposed `uqi` schema, validate the active Auth user and check that tickets belong to that user. Anonymous REST roles cannot execute player or reviewer RPCs.

## Hints and economy

Hints are ordered: (1) direction, (2) narrowing clue, (3) stronger clue that still does not disclose the answer. Both games currently have free hint policies. UQI does not debit game-specific coins because those wallets remain in separate game databases. Coin billing must be implemented as an atomic transaction inside the relevant game's Supabase database before enabling paid hints.

## Offline mode

Games may cache approved question text/options for display, but a secure online answer check requires connectivity. Do not ship the answer key in a cache used for competitive rewards. Offline rewards need a separate signed/reconciliation design; they must not be trusted from a modified client.

## No client secrets

The Flutter apps use a Supabase publishable key only. Never put a secret/service-role key in Dart source, build defines, web bundles, APKs or AABs. Review and authoring writes occur through authenticated reviewer RPC gates, not direct table writes.


## Content authoring

Question drafts are authored through Flutter Web as JSON, singly or in batches up to 50. Import stores source evidence, answer, explanation, hints, target audience and difficulty assessment. A deterministic queue gate rejects incomplete questions. Verification is a separate record; manual verification and final approval must be performed by different qualified reviewers. Child-content safety requires a qualified child-safety reviewer.

The admin console can inspect stage plans and question review queue, create drafts, queue them, record independent verification and approve/reject/request changes. No draft becomes playable just because it was imported.
