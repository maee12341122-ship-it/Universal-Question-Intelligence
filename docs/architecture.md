# UQI architecture and delivery gates

## Separation of responsibilities

- **UQI:** reusable question content, evidence records, review state, difficulty metadata, game registrations and aggregated question analytics.
- **Each game:** players, identities, progress, XP, coins, purchases, sessions and per-player adaptive state. These are never moved into UQI.
- **Node API:** trusted server boundary. It uses the server-only Supabase secret key; clients never receive it.
- **Supabase:** private `uqi` schema, RLS enabled, no table or routine grants for browser/mobile roles.

## Content lifecycle

`draft → pending_review → verified → approved`

Rejected or expired items are never served. Verification and editorial approval are separate records. `approved` is protected by a database trigger and the `uqi.publish_question()` function; server code cannot skip the quality gate by updating status directly.

## Publication invariants

1. Question must have an active category and a canonical answer.
2. MCQ must contain four unique non-empty options and exactly one correct option matching the canonical answer.
3. Exactly three distinct, non-empty hints are required. A deterministic check catches exact answer leakage; reviewers check whether hints are genuinely progressive and not misleading.
4. Explanation must explain the fact or reasoning, not merely repeat the answer.
5. At least one traceable source must include a URL or a meaningful evidence excerpt with a human-assessed reliability score.
6. Latest verification run must pass with the configured confidence threshold. Model confidence is only a gate signal, not proof.
7. Difficulty assessment must match its level rubric and explain the reasoning-step estimate and expected success band.
8. Latest human review must approve. Islamic-category items also require a qualified Islamic reviewer and primary-text or academic/official evidence.
9. Football/time-sensitive facts require `as_of_at`; expired content is not served.
10. Exact and near-duplicate candidates require manual resolution before publication.

## Difficulty model

- Level 1: direct recall / one clear step.
- Level 2: familiar knowledge / one or two steps.
- Level 3: connect concepts / two or three steps.
- Level 4: multi-clue analysis / three to five steps.
- Level 5: advanced or multi-constraint reasoning / four to eight steps.

Initial success-rate bands are overlapping calibration targets, not universal truths. Content experts assess reasoning steps and assumptions. Real performance data calibrates an item after at least 30 attempts; out-of-band performance triggers review, not automatic relabelling.

## Player progression

The game owns per-player skill state. The shared helper uses a five-answer window and changes at most one level at a time: increase at 80% or better, decrease at 40% or worse or after three consecutive misses, otherwise hold. Response time is collected as a diagnostic measure but does not independently punish a player or trigger a level change.

## Duplicate detection

Arabic normalization removes diacritics, standardizes common letter variants and canonicalizes punctuation/spacing for exact hashes. PostgreSQL trigram similarity provides near-duplicate candidates. Similarity is a review signal, not a claim that two questions have identical meaning; semantic embedding search can be added when an approved embedding provider is configured.

## Scale and resilience

Use bounded generation batches, durable job records, idempotency keys, retry limits, backoff, pagination and atomic aggregate analytics. Never generate or publish 100,000 questions in a single request. Separate provider calls from content validation and approval.

## Security and operations

- Store only hashed game API keys; display a generated game key once.
- Never return correct answers in the normal question feed.
- Use server-side checking for online answers and aggregate analytics.
- `uqi` must be added to Data API Exposed schemas to use PostgREST. Schema usage for public roles does not grant table/function privileges; verify this after configuration.
- Use HTTPS, production secret storage, gateway rate limiting, observability, backup/restore drills and least-privilege reviewer roles.
