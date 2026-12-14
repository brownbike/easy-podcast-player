import 'package:epp/data/parent/pin_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late InMemorySecretStore store;
  late PinService service;

  setUp(() {
    now = DateTime(2026, 1, 1, 12);
    store = InMemorySecretStore();
    service = PinService(store: store, now: () => now);
  });

  test('not set until a PIN is chosen', () async {
    expect(await service.isSet(), isFalse);
    await service.setPin('1234');
    expect(await service.isSet(), isTrue);
  });

  test('rejects PINs that are not 4-6 digits', () async {
    expect(() => service.setPin('12'), throwsArgumentError);
    expect(() => service.setPin('1234567'), throwsArgumentError);
    expect(() => service.setPin('12ab'), throwsArgumentError);
  });

  test('the PIN is not stored in plain text', () async {
    await service.setPin('1234');
    for (final key in ['pin_hash', 'pin_salt']) {
      expect(await store.read(key), isNot(contains('1234')));
    }
  });

  test('verify accepts the right PIN and rejects a wrong one', () async {
    await service.setPin('1234');
    expect((await service.verify('1234')).status, PinStatus.ok);
    expect((await service.verify('0000')).status, PinStatus.wrong);
  });

  test('locks after 5 wrong attempts, even for the right PIN', () async {
    await service.setPin('1234');
    for (var i = 0; i < 4; i++) {
      expect((await service.verify('0000')).status, PinStatus.wrong);
    }
    final fifth = await service.verify('0000');
    expect(fifth.status, PinStatus.locked);
    expect(fifth.lockedFor, PinService.baseLock);
    expect((await service.verify('1234')).status, PinStatus.locked);
  });

  test('unlocks after the lock expires and the next lock is longer', () async {
    await service.setPin('1234');
    for (var i = 0; i < 5; i++) {
      await service.verify('0000');
    }
    now = now.add(const Duration(minutes: 6));
    for (var i = 0; i < 4; i++) {
      expect((await service.verify('0000')).status, PinStatus.wrong);
    }
    final second = await service.verify('0000');
    expect(second.lockedFor, PinService.baseLock * 2);
  });

  test('a correct PIN resets the failure count', () async {
    await service.setPin('1234');
    for (var i = 0; i < 4; i++) {
      await service.verify('0000');
    }
    await service.verify('1234');
    for (var i = 0; i < 4; i++) {
      expect((await service.verify('0000')).status, PinStatus.wrong);
    }
  });

  test('changePin needs the current PIN', () async {
    await service.setPin('1234');
    expect((await service.changePin('0000', '5678')).status, PinStatus.wrong);
    expect((await service.verify('1234')).status, PinStatus.ok);
    expect((await service.changePin('1234', '5678')).status, PinStatus.ok);
    expect((await service.verify('5678')).status, PinStatus.ok);
    expect((await service.verify('1234')).status, PinStatus.wrong);
  });
}
