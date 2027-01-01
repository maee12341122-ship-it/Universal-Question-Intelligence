# UQI Admin (Flutter Web)

This reviewer console connects directly to Supabase Auth and reviewer RPCs. It does not use Node.js or Edge Functions.

```bash
flutter pub get
flutter analyze
flutter test
flutter build web --release
```

The signed-in user must have a qualified row in `uqi.reviewer_profiles`. Never add a service-role key to this Flutter app.
