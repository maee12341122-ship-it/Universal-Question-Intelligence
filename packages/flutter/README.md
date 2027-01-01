# UQI Flutter SDK

This package connects directly to Supabase. No Node.js API, Edge Function or service-role key is needed by the client.

## Setup

```yaml
dependencies:
  uqi_flutter:
    path: packages/flutter
  supabase_flutter: ^2.18.6
```

Initialize Supabase once in the host game, then:

```dart
final uqi = UqiClient(supabase: Supabase.instance.client);
await uqi.ensurePlayerSession();
final stage = await uqi.getStage(
  gameCode: 'world_alabqari',
  stageNumber: 1001,
);
```

For the younger game use `little_genius`. Answer checking and hint sequencing happen in Postgres RPC functions. Correct answers are not returned by the stage feed.

Run `flutter pub get`, `flutter analyze` and `flutter test` in this package.
