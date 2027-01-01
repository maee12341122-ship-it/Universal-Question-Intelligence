import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uqi_admin/main.dart';

void main() {
  testWidgets('shows the reviewer sign-in screen', (tester) async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await tester.pumpWidget(UqiAdminApp(client: client));
    await tester.pump();
    expect(find.text('دخول المراجع والإدارة'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await client.dispose();
  });
}
