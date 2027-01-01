# UQI Flutter and Supabase setup

## 1. Supabase project

- Project ref: `tvcxlktwbfcprbiyvink`
- URL: `https://tvcxlktwbfcprbiyvink.supabase.co`
- The private `uqi` schema is not exposed through PostgREST.
- Player and reviewer access is through public RPC wrappers only. Do not grant direct table access to `anon` or `authenticated`.

Enable **Authentication → Sign In / Providers → Anonymous Sign-Ins** if game players will use the SDK's anonymous UQI session. Alternatively, sign in with an established UQI Auth identity.

## 2. Player apps

Add the local package to each game's `pubspec.yaml`:

```yaml
dependencies:
  uqi_flutter:
    path: ../../Universal-Question-Intelligence/packages/flutter
```

Adjust the relative path to match the game repository layout. Initialize Supabase in the game once with the project URL and publishable key, then create:

```dart
final uqi = UqiClient(supabase: Supabase.instance.client);
await uqi.ensurePlayerSession();
```

Get a stage:

```dart
final stage = await uqi.getStage(
  gameCode: 'world_alabqari', // use little_genius for العبقري الصغير
  stageNumber: 1001,
  language: 'ar',
);
```

Submit a multiple-choice answer:

```dart
final result = await uqi.submitAnswer(
  ticketId: stage.questions.first.ticketId,
  optionOrder: selectedOptionOrder,
  responseMs: elapsed.inMilliseconds,
);
```

Reveal hints in order:

```dart
final hint = await uqi.getHint(
  ticketId: stage.questions.first.ticketId,
  hintOrder: 1,
);
```

## 3. Flutter Web administration

```bash
cd apps/admin_flutter
flutter pub get
flutter build web --release \
  --dart-define=UQI_SUPABASE_URL=https://tvcxlktwbfcprbiyvink.supabase.co \
  --dart-define=UQI_SUPABASE_PUBLISHABLE_KEY=sb_publishable_cqPrRDVATeYXdu57-hIV1Q_b5Tw3usy
```

Publish the generated `build/web` directory to any static Flutter Web host. The admin console authenticates directly with Supabase Auth; no Node server is required.

## 4. Reviewer onboarding

1. Create a reviewer in Supabase **Authentication → Users**.
2. Copy the Auth user UUID.
3. Insert a reviewer profile in the SQL Editor, granting only the reviewer’s verified expertise:

```sql
insert into uqi.reviewer_profiles
  (user_id, display_name, expertise_categories, is_qualified)
values
  ('AUTH_USER_UUID', 'Reviewer name', array['science','culture','puzzles'], true);
```

Only genuinely qualified reviewers should receive `islamic` or `islamic_studies` expertise. Child-content reviewers should be qualified to review child safety and reading level as well.

## 5. Hint and coin policy

Both games start with free hints. UQI does not access the coin wallet in either game database. Keep hints free until a game-specific Supabase RPC can atomically debit that game's wallet. Do not trust a client-only coin decrement.

## 6. Content and release

The stage blueprint contains 5,000 stage rows for each game, but only 1,000 legacy stage slots are flagged as preserved. New stages 1,001–5,000 remain planned until approved content is added. A stage needs its required question assignments and must pass the database publication gate. Do not mark placeholder records as playable.

## Security boundary

Only the publishable key belongs in Flutter. Never ship `SUPABASE_SECRET_KEY`, `service_role` or database passwords. Answer keys stay in the private schema and are checked by SQL functions; standard stage feeds never return correct answers. The Supabase Auth user must have an active session, and tickets are bound to that Auth user.
