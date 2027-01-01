# Direct Flutter integration

UQI has no Node API. The Flutter package uses `supabase_flutter` and calls the public Supabase RPC facade.

## Dependency from either game repository

```yaml
dependencies:
  uqi_flutter:
    git:
      url: https://github.com/maee12341122-ship-it/Universal-Question-Intelligence.git
      ref: main
      path: packages/flutter
```

## Initialize a separate UQI client

Both games already have their own Supabase project and player data. **Do not replace the game's existing Supabase client.** Create a second client for UQI:

```dart
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uqi_flutter/uqi_client.dart';

final uqiSupabase = SupabaseClient(
  'https://tvcxlktwbfcprbiyvink.supabase.co',
  'sb_publishable_cqPrRDVATeYXdu57-hIV1Q_b5Tw3usy',
);
final uqi = UqiClient(supabase: uqiSupabase);
await uqi.ensurePlayerSession();
```

The UQI project must have Anonymous Sign-Ins enabled for this automatic guest session. Alternatively, authenticate a dedicated UQI user. This session is separate from the game's existing login.

The current game wrappers save the UQI session JSON in each app's local preferences under a game-specific key and restore it on the next launch. This keeps the UQI guest identity stable on the same installation without replacing or clearing the game's own Supabase session. A local app-data reset or reinstall can still remove the anonymous identity; cross-device continuity requires linking the UQI identity to a durable sign-in method. Retryable network failures do not intentionally clear the saved session.

## Game codes

- عالم العبقري: `world_alabqari`
- العبقري الصغير: `little_genius`

## Read the world and stage catalogue

```dart
final worlds = await uqi.getWorlds(gameCode: 'little_genius');
final world11 = await uqi.getWorldStages(
  gameCode: 'little_genius',
  worldNumber: 11,
);
final playable = world11.where((stage) => stage.isPlayable).toList();
```

The catalogue includes 50 worlds and 100 stage slots per world. A slot with `planned` status is not playable. Only a `published` stage can be fetched with `getStage`.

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

For a short-answer or logic item, pass `answer: typedAnswer` instead of `optionOrder`. For structured interactions, send the canonical serialized interaction value that matches the question's private answer contract.

## Progressive hints

```dart
final hint1 = await uqi.getHint(ticketId: question.ticketId, hintOrder: 1);
final hint2 = await uqi.getHint(ticketId: question.ticketId, hintOrder: 2);
final hint3 = await uqi.getHint(ticketId: question.ticketId, hintOrder: 3);
```

Hints must be requested in order. Current game policies make all three hints free. The intended free/ad/coin economy is not enabled until each game's wallet and rewarded-ad verification are connected safely; UQI does not debit either game's wallet.

## Keep game state in the game

Store each player's opened/unlocked stages, coins, XP, purchase records and progression in that game's current database. UQI Auth UID is used to bind gameplay tickets and rate-limit attempts; it is not a replacement for the game's existing player account. If the player uses an anonymous UQI identity, its cross-device continuity depends on linking or restoring that UQI identity.

## Offline and fairness

The games may cache approved prompts and choices for offline display, but the secure answer RPC needs connectivity. Do not include answer keys in distributed question packs where the result affects valuable rewards. The app-side difficulty helper is a recommendation; persist player-specific difficulty in the game's own database.

## Existing 1,000 stages

The UQI stage plan flags stage numbers 1–1,000 as legacy-preserved placeholders. It does not import or overwrite the existing local game content or player progress. The 4,000 new stages per game remain planned until actual questions pass source, verification, difficulty and reviewer gates.
