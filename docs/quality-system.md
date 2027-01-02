# Question quality and trust system

## 1. The non-negotiable rule

Generation never equals publication. Generated material stays `draft` until it passes deterministic validation, evidence review, independent verification, difficulty assessment and human approval.

## 2. Answer correctness

- Store one canonical answer and, for short-answer items, accepted variants.
- MCQ: exactly four distinct options; exactly one option marked correct; the canonical answer must equal that option.
- True/false: the canonical answer must be one of the accepted true/false values.
- Logic questions: retain a reproducible reasoning explanation/proof and have a reviewer solve the item independently.
- Record verification runs separately from human reviews. A high model confidence score is not proof.

## 3. Evidence standard

Each published question needs at least one traceable source URL or a meaningful evidence excerpt. Prefer primary and official sources; use academic references for scientific and historical material. Record publisher, access date, publication date where available, evidence excerpt and a human-assessed reliability score.

For Islamic content, require a primary text or qualified academic/official reference and a reviewer whose profile is marked qualified for Islamic studies. Questions asking for disputed rulings are not auto-approved. Distinguish clear scriptural text from interpretation and record the relevant school/context when applicable.

Football facts are date-sensitive. Store `as_of_at` and refresh or expire content when squad, table, score, record or competition information changes.

## 4. Difficulty rubric

| Level | Label | Reasoning expectation | Initial target success rate |
|---|---|---|---:|
| 1 | Very easy | Direct recall / 0–1 step | 80–97% |
| 2 | Easy | Familiar knowledge / 1–2 steps | 68–88% |
| 3 | Medium | Connect facts / 2–3 steps | 48–72% |
| 4 | Hard | Multi-clue analysis / 3–5 steps | 28–55% |
| 5 | Very hard | Advanced / multi-constraint / 4–8 steps | 10–35% |

Bands overlap intentionally; the rubric is an initial operating hypothesis. Content experts assess the reasoning steps and assumptions. Real performance data calibrates the item after a meaningful sample (minimum 30 attempts in the first pass). High success outside the band means review for an item that is too easy or mislabelled. Low success means review for excessive difficulty, ambiguity, bad answer key, language mismatch or poor hints. Do not automatically relabel an item without review.

## 5. Progressive hints

Hint 1 should orient the player without naming the answer. Hint 2 should narrow the method, relation or knowledge area. Hint 3 should provide a strong clue but still require the player to produce the answer. Hints must be distinct, ordered, factually valid and must not contradict one another. Deterministic validation catches exact answer leakage; a human reviewer must check semantic leakage and progression.

## 6. Duplicate and ambiguity checks

Normalize Arabic diacritics and common orthographic variants for exact hashes. Use trigram similarity to queue likely paraphrases for review. Reviewers should also look for two possible correct answers, missing context, undefined time periods, ambiguous pronouns, translation drift and distractors that are obviously invalid.

## 7. Release policy

Only `approved` and non-expired items may be distributed. The public feed never returns canonical answers, explanations or evidence. Answer checking happens server-side for online play. Offline packs are a separate game integration decision because any answer key shipped to a device can be extracted; online reward/economy decisions must not trust an unverified client result.

## 8. Known limits

Automated checks catch structure, exact answer-option consistency, hint duplication/leakage patterns, evidence metadata gaps and duplicate candidates. They cannot guarantee that a source actually supports a claim, prove a complex answer, or judge every ambiguity. Those require source inspection and qualified human review. AI provider integration and automated source retrieval are not yet enabled.


## 9. Multi-game stage distribution

UQI tracks two separate game catalogs: `world_alabqari` (عالم العبقري) and `little_genius` (العبقري الصغير). Each has a 5,000-stage plan arranged as 50 worlds × 100 stages. The first 1,000 stage numbers are marked legacy-preserved and are not overwritten; stages 1,001–5,000 are planned placeholders until content is reviewed and attached. Planned does not mean playable.

New stage targets are distributed through five world tiers. Within a tier, the stage slots contain a controlled mixture of the five difficulty levels instead of making every question in a world identical. The exact question still needs its own rubric assessment and the live success-rate calibration. A target difficulty is a selection guide, not permission to weaken quality checks.

## 10. Child-content policy

The العبقري الصغير catalog accepts only questions tagged `children` or `family`, with `content_safety_status=approved` and `is_sensitive=false`. Review wording, reading load, factual context, distractors and hints for the intended child audience. A question that fails the child-content gate cannot be attached to a little-genius stage.

## 11. Progressive hints

- Hint 1: a direction or topic cue; it should help the player begin thinking.
- Hint 2: a narrowing clue, relationship or removal of an obviously wrong path.
- Hint 3: a strong clue or near-step explanation that still does not state the canonical answer.

Hint order is enforced by Postgres and associated with the player's short-lived stage ticket. Both games currently use free hints. UQI records usage but does not debit either game's separate coin wallet. Paid hints must not be enabled until the relevant game's own Supabase transaction can debit its wallet atomically.

## 12. Publishing and invalidation

A stage stays planned/draft until it has the required number of approved, unexpired question assignments. Direct publication is only through the database publish gate. If a question is edited, unapproved, expires, or loses child-safety approval, dependent published stages are moved back to review and are no longer served.


## Authoring and independent verification

The Flutter Web reviewer console can create a single question draft or import a JSON batch of up to 50. Import creates drafts only; it does not publish. Before a draft can enter the review queue, deterministic checks require the correct answer, four distinct MCQ choices with one correct choice, three distinct hints, traceable evidence, a reliability score of at least 0.65, and a difficulty assessment that fits the rubric. Potential duplicates are flagged for review.

A qualified reviewer records an independent verification result (pass/fail/uncertain) with findings. Passing verification requires at least 0.90 confidence. If verification is manual, the person who performed it cannot be the person who approves the question. A separate qualified reviewer must approve. AI confidence is not proof and the current Flutter/Supabase-only setup does not run a model provider inside the mobile client.

For child-targeted questions, a qualified child-safety reviewer must approve the safety status. The younger game only accepts child/family content marked safety-approved and not sensitive. Never treat an example source URL in the JSON template as evidence; replace it with a real source and a meaningful excerpt.


## 13. Curriculum-aware authoring preflight

The Flutter admin now runs \`validateQuestionDraftInput\` before any draft-creation RPC. It checks batch size, supported category/type, answer-to-option consistency, ordered distinct hints, exact hint answer leakage, source URL and evidence excerpt, reliability score, difficulty rubric fit, Arabic-normalized duplicate candidates and, for child questions, age-band and learning metadata. A failed batch is not submitted.

Child-audience drafts must include \`learningObjective\`, \`skill\`, \`ageBand\`, \`cognitiveProcess\` and \`misconceptionTargeted\` in \`questionPayload\`, plus \`contentTheme\`, \`curriculumTag\`, \`ageMin\` and \`ageMax\`. The client preflight is not a trusted publication control; the private database gate remains authoritative.

The admin verification action requires a human-selected verdict, a manually entered confidence estimate and explicit checks for independent solving, source support, option correctness, hint progression, age/safety and difficulty. It no longer submits a hard-coded confidence value or pre-filled successful findings. The RPC still enforces qualified reviewer expertise and a passing confidence threshold; approval must be completed by a different qualified reviewer.
  


## 14. Database-enforced child content gates

Migration \`016_child_safe_question_content_gate.sql\` adds a private PostgreSQL validator used by the authoritative publication, assignment and stage-publication paths. For questions assigned to العبقري الصغير, the database requires a children/family audience, an approved safety status, non-sensitive content, an age range within 3–14, a matching supported age band, a learning objective, skill, cognitive process, misconception target, content theme and curriculum tag.

The database also requires qualified child-safety expertise for verification and approval of child/family questions. A player-stage assignment for العبقري الصغير is rejected when the question language or target difficulty differs from the stage, or when the child-content gate fails. Stage publication rechecks this gate even after assignment.

These are enforcement checks, not content generation. They do not create questions, invent evidence, or waive human source inspection. They preserve old player data and legacy stage records.
