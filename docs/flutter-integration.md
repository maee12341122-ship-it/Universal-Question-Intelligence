# Flutter integration

Add `http` to the game's dependencies, copy `packages/flutter/lib/uqi_client.dart` into a shared package or the game, then configure:

```dart
final uqi = UqiClient(
  apiBaseUrl: 'https://YOUR-UQI-API-HOST',
  gameApiKey: const String.fromEnvironment('UQI_GAME_KEY'),
);
```

Fetch a batch:

```dart
final page = await uqi.fetchQuestions(
  category: 'puzzles',
  difficulty: 2,
  language: 'ar',
  limit: 10,
);
final question = page.questions.first;
```

Check a multiple-choice answer once:

```dart
final result = await uqi.checkAnswer(
  ticket: question.ticket,
  optionOrder: selectedOptionOrder,
  hintUsed: 1,
  responseMs: elapsed.inMilliseconds,
);
```

For short answers, pass `answer: typedAnswer` instead of `optionOrder`. A ticket is single-use and expires after ten minutes. Fetch a new question ticket for a new attempt. Do not send the canonical answer or question ID to the answer-check endpoint.

**Security:** a game key compiled into a mobile app can be extracted, so it is a public app identifier, not a secret. Keep player accounts and economy data in the game database. Do not award valuable XP, coins or purchases solely from client-reported results. For production rewards, add per-player authentication plus Play Integrity/App Attest verification and distributed rate limiting. Offline answer checking is not included in this SDK; cached content can be displayed offline, but the secure answer endpoint requires a live connection.
