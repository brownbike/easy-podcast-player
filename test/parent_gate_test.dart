import 'package:epp/data/parent/pin_service.dart';
import 'package:epp/ui/parent/parent_gate_screen.dart';
import 'package:epp/ui/parent/parent_providers.dart';
import 'package:epp/ui/parent/parent_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(PinService service) => ProviderScope(
      overrides: [pinServiceProvider.overrideWithValue(service)],
      child: const MaterialApp(home: ParentGateScreen()),
    );

void main() {
  testWidgets('first visit sets a PIN and opens the Parent section', (tester) async {
    final service = PinService(store: InMemorySecretStore());
    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();

    expect(find.text('Choose a PIN'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'PIN'), '1234');
    await tester.enterText(find.widgetWithText(TextField, 'Confirm PIN'), '1234');
    await tester.tap(find.text('Set PIN'));
    await tester.pumpAndSettle();

    expect(find.byType(ParentScreen), findsOneWidget);
    expect(await service.isSet(), isTrue);
  });

  testWidgets('mismatched confirmation does not set a PIN', (tester) async {
    final service = PinService(store: InMemorySecretStore());
    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'PIN'), '1234');
    await tester.enterText(find.widgetWithText(TextField, 'Confirm PIN'), '4321');
    await tester.tap(find.text('Set PIN'));
    await tester.pumpAndSettle();

    expect(find.text('The PINs do not match.'), findsOneWidget);
    expect(await service.isSet(), isFalse);
  });

  testWidgets('wrong PIN stays on the gate, right PIN opens the section', (tester) async {
    final service = PinService(store: InMemorySecretStore());
    await service.setPin('1234');
    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '0000');
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong PIN.'), findsOneWidget);
    expect(find.byType(ParentScreen), findsNothing);

    await tester.enterText(find.byType(TextField), '1234');
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.byType(ParentScreen), findsOneWidget);
  });
}
