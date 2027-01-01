# Direct Flutter integration

UQI has no Node API. The Flutter package uses `supabase_flutter` and calls the public Supabase RPC facade.

## Dependency

```yaml
dependencies:
  uqi_flutter:
    path: ../Universal-Question-Intelligence/packages/flutter
  supabase_flutter: ^2.18.6
```

## Initialization

Initialize the UQI Supabase project once in the app:

```dart
await Supabase.initialize(
  url: 'https://tvcxlktwbfcprbiyvink.supabase.co',
  publishableKey: 'sb_publishable_cqPrRDVATeYXdu57-hIV1Q_b5Tw3usy',
);
final uqi = UqiClient(supabase: Supabase.instance.client);
await uqi.ensurePlayerSession();
```

Anonymous sign-ins must be enabled in UQI Auth for the SDK's anonymous mode. If the game signs into a normal UQI Auth user, the SDK reuses that session.

## Game codes

- عالم العبقري: `world_alabqari`
- العبقري الصغير: `little_genius`

## Get a stage

```dart
final bundle = await uqi.getStage(
  gameCode: 'little_genius',
  stageNumber: 1001,
  language: 'ar',
);
final question = bundle.questions.first;
```

## Submit an answer

```dart
final result = await uqi.submitAnswer(
  ticketId: question.ticketId,
  optionOrder: selectedOptionOrder,
  responseMs: elapsed.inMilliseconds,
);
```

For a short-answer or logic item, pass `answer: typedAnswer` instead of `optionOrder`.

## Progressive hints

```dart
final hint1 = await uqi.getHint(ticketId: question.ticketId, hintOrder: 1);
final hint2 = await uqi.getHint(ticketId: question.ticketId, hintOrder: 2);
final hint3 = await uqi.getHint(ticketId: question.ticketId, hintOrder: 3);
```

Hints must be requested in order. Current game policies make all three hints free. A coin cost is not enabled until the relevant game’s own Supabase wallet RPC can debit atomically.

## Keep game state in the game

Store each player's opened/unlocked stages, coins, XP, purchase records and progression in that game's current database. UQI's Auth UID is used to bind gameplay tickets and rate-limit attempts; it is not a replacement for the game's existing player account.

## Offline and fairness

The games may cache approved prompts and choices for offline display, but the secure answer RPC needs connectivity. Do not include answer keys in distributed question packs where the result affects valuable rewards. The app-side difficulty helper is a recommendation; persist player-specific difficulty in the game's own database.


## Read the world and stage catalogue

```dart
final worlds = await uqi.getWorlds(gameCode: 'little_genius');
final world11 = await uqi.getWorldStages(
  gameCode: 'little_genius',
  worldNumber: 11,
);
final playable = world11.where((stage) => stage.isPlayable).toList();
```

The catalogue includes 50 worlds and 100 stage slots per world. A slot with `planned` status is not playable. Only a `published` stage can be fetched with `getStage`. The first 1,000 stage numbers are marked as legacy-preserved placeholders in UQI; the original app content and progress remain in the game repository until a separately tested import/mapping is completed.
