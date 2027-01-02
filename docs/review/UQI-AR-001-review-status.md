# UQI-AR-001 — Repository review status

**Batch:** 50 Arabic draft questions  
**State:** repository draft only; not import-ready and not publishable.

## Repository compatibility corrections

The first batch used subject labels that are not UQI category codes. The repository currently supports only `culture`, `football`, `islamic`, `puzzles`, and `science`. Preserve the original subject as `subcategory` and map only the top-level category:

| Original subject | UQI category | Count |
|---|---|---:|
| science | science | 16 |
| math | culture | 14 |
| geography | culture | 7 |
| language | culture | 7 |
| logic | puzzles | 6 |

This is a compatibility mapping, not a claim that all curriculum subjects are semantically identical. Keep `subcategory` as the subject discriminator.

## Blocking items

- Source URLs and excerpts are candidate evidence only. They still need independent opening and claim-to-excerpt checking.
- Do not assign a numeric reliability score without a qualified assessment.
- Do not invent estimated success rates. These require a pilot sample and calibration.
- No qualified reviewer profiles currently exist in the connected UQI database.
- No independent verification or human approval has been recorded.
- No question rows, source rows, review rows, verification runs, or stage assignments have been inserted into the database.

## Automated structure checked

The draft contains 50 questions, four options per question, one marked correct answer, three ordered hints, Arabic content, age bands, learning metadata, and draft-only status. Structural checks do not prove factual correctness, source support, hint quality, child suitability, or empirical difficulty.

## Required next steps before import

1. Independently verify every source URL and confirm its excerpt supports the exact claim.
2. Have an appropriately qualified person assess each source and assign reliability scores.
3. Review the answer key, distractors, language, hint progression, ambiguity, and child suitability.
4. Run a pilot and populate difficulty calibration from observed data; do not estimate it by guess.
5. Have an independent qualified verifier record a passing result, then a different qualified reviewer approve.
6. Import only after the repository preflight passes. Keep every item in `draft` until the database gate permits review and publication.

## Safety boundary

No database publication, stage assignment, legacy-stage edit, player-progress change, coin/XP change, or reviewer impersonation was performed as part of this batch.
