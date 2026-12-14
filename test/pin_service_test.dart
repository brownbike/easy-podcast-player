import 'package:epp/data/parent/pin_service.dart';
import 'support/fakes.dart';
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

  test('the PIN is not stored as it was typed', () async {
    await service.setPin('1234');
    for (final value in store.map.values) {
      expect(value, isNot('1234'));
    }
  });

  test('the same PIN gets a different hash each time it is set', () async {
    final otherStore = InMemorySecretStore();
    await service.setPin('1234');
    await PinService(store: otherStore).setPin('1234');
    // Different salts: a leaked hash cannot be matched across installs.
    expect(store.map['pin_hash'], isNot(otherStore.map['pin_hash']));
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

  test('verify with no PIN stored, or a mangled one, is just a wrong PIN',
      () async {
    expect((await service.verify('1234')).status, PinStatus.wrong);
    await service.setPin('1234');
    store.map['pin_hash'] = 'garbage';
    expect((await service.verify('1234')).status, PinStatus.wrong);
  });

  test('a failed write while changing the PIN keeps the old PIN working',
      () async {
    final flaky = InMemorySecretStore();
    final svc = PinService(store: flaky, now: () => now);
    await svc.setPin('1234');
    flaky.failWrites = true;
    // Verify itself writes nothing on success except deletes, so only the
    // PIN write fails.
    await expectLater(svc.changePin('1234', '5678'), throwsStateError);
    flaky.failWrites = false;
    expect((await svc.verify('1234')).status, PinStatus.ok);
    expect((await svc.verify('5678')).status, PinStatus.wrong);
  });

  test('lockouts grow but never pass the maximum', () async {
    await service.setPin('1234');
    var longest = Duration.zero;
    for (var round = 0; round < 12; round++) {
      for (var i = 0; i < PinService.attemptsBeforeLock; i++) {
        final check = await service.verify('0000');
        if (check.status == PinStatus.locked) longest = check.lockedFor!;
      }
      now = now.add(const Duration(hours: 2));
    }
    expect(longest, PinService.maxLock);
  });

  test('a lockout ends once its time has passed', () async {
    await service.setPin('1234');
    for (var i = 0; i < 5; i++) {
      await service.verify('0000');
    }
    now = now.add(const Duration(minutes: 4));
    expect((await service.verify('1234')).status, PinStatus.locked);
    now = now.add(const Duration(minutes: 2));
    expect((await service.verify('1234')).status, PinStatus.ok);
  });

  test('setting the clock back never locks for longer than the maximum',
      () async {
    await service.setPin('1234');
    for (var i = 0; i < 5; i++) {
      await service.verify('0000');
    }
    now = now.subtract(const Duration(days: 30));
    final check = await service.verify('1234');
    expect(check.status, PinStatus.locked);
    expect(check.lockedFor, PinService.maxLock);
  });

  test('a PIN value from an older build counts as no PIN', () async {
    store.map['pin_hash'] = 'oldstyle';
    expect(await service.isSet(), isFalse);
    await service.setPin('1234');
    expect((await service.verify('1234')).status, PinStatus.ok);
  });

  test('simultaneous wrong guesses are all counted', () async {
    await service.setPin('1234');
    final checks = await Future.wait([
      for (var i = 0; i < 5; i++) service.verify('0000'),
    ]);
    expect(checks.last.status, PinStatus.locked);
    expect((await service.verify('1234')).status, PinStatus.locked);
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
