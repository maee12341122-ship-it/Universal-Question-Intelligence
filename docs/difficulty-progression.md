# Difficulty progression integration

The Dart reference implementation is `packages/flutter/lib/uqi_difficulty.dart`.

Recommended player policy:

- Begin a new player at difficulty 1 (or restore the level stored in that game's own player-progress database).
- Evaluate a rolling window of five completed answers.
- Raise exactly one level at 80% accuracy or higher.
- Lower exactly one level at 40% accuracy or lower, or after three consecutive incorrect answers.
- Otherwise keep the current level. Never jump multiple levels after one streak.
- Store per-player progression in the game database, not in the shared UQI content database.

Item difficulty is a separate measurement. UQI flags a question for review after at least 30 attempts if its observed success rate falls outside the target band. This is not an automatic difficulty relabel because ambiguity, translation quality, bad distractors, outdated facts or a wrong answer key can also cause poor results.
