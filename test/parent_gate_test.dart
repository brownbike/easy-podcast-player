import 'package:epp/data/catalog/device_catalog.dart';
import 'package:epp/data/parent/pin_service.dart';
import 'package:epp/ui/parent/parent_gate_screen.dart';
import 'package:epp/ui/parent/parent_providers.dart';
import 'package:epp/ui/parent/parent_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

Widget _wrap(PinService service) => ProviderScope(
      overrides: [
        pinServiceProvider.overrideWithValue(service),
        ...parentOverrides(DeviceCatalog(seed: TwoPodcastSeed())),
      ],
      child: const MaterialApp(home: ParentGateScreen()),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('first visit sets a PIN and opens the Parent section',
      (tester) async {
    final service = PinService(store: InMemorySecretStore());
    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();

    expect(find.text('Choose a PIN'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'PIN'), '1234');
    await tester.enterText(
        find.widgetWithText(TextField, 'Confirm PIN'), '1234');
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
    await tester.enterText(
        find.widgetWithText(TextField, 'Confirm PIN'), '4321');
    await tester.tap(find.text('Set PIN'));
    await tester.pumpAndSettle();

    expect(find.text('The PINs do not match.'), findsOneWidget);
    expect(await service.isSet(), isFalse);
  });

  testWidgets('wrong PIN stays on the gate, right PIN opens the section',
      (tester) async {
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

  testWidgets('a locked gate says how long to wait', (tester) async {
    final service = PinService(store: InMemorySecretStore());
    await service.setPin('1234');
    for (var i = 0; i < PinService.attemptsBeforeLock; i++) {
      await service.verify('0000');
    }
    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '1234');
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Try again in 5 min'), findsOneWidget);
    expect(find.byType(ParentScreen), findsNothing);
  });

  testWidgets('unreadable secure storage shows an error and can retry',
      (tester) async {
    await tester.pumpWidget(_wrap(PinService(store: BrokenSecretStore())));
    await tester.pumpAndSettle();

    expect(find.text(pinStorageText), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('storage failing while unlocking is reported, not thrown',
      (tester) async {
    final store = _FlakySecretStore();
    final service = PinService(store: store);
    await service.setPin('1234');
    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();

    store.broken = true;
    await tester.enterText(find.byType(TextField), '1234');
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.text(pinStorageText), findsOneWidget);
  });

  testWidgets('Change PIN needs a matching confirmation', (tester) async {
    final service = PinService(store: InMemorySecretStore());
    await service.setPin('1234');
    await tester.pumpWidget(ProviderScope(
      overrides: [
        pinServiceProvider.overrideWithValue(service),
        ...parentOverrides(DeviceCatalog(seed: TwoPodcastSeed())),
      ],
      child: const MaterialApp(home: ParentScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change PIN'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Current PIN'), '1234');
    await tester.enterText(find.widgetWithText(TextField, 'New PIN'), '5678');
    await tester.enterText(
        find.widgetWithText(TextField, 'Confirm new PIN'), '5679');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('The new PINs do not match.'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextField, 'Confirm new PIN'), '5678');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Change PIN'), findsOneWidget); // only the list row
    expect((await service.verify('5678')).status, PinStatus.ok);
  });
}

const pinStorageText = "Couldn't open secure storage. Try again.";

/// Works until [broken] is set, then fails like a lost Keystore key.
class _FlakySecretStore extends InMemorySecretStore {
  bool broken = false;
  @override
  Future<String?> read(String key) async {
    if (broken) throw StateError('keystore');
    return super.read(key);
  }
}
