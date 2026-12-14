import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Minimal string key/value store, so the PIN logic can be tested without
/// the Android keystore.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureSecretStore implements SecretStore {
  SecureSecretStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

enum PinStatus { ok, wrong, locked }

class PinCheck {
  const PinCheck(this.status, {this.lockedFor});
  final PinStatus status;

  /// How long until another attempt is allowed. Set when [status] is locked.
  final Duration? lockedFor;
}

/// Guards the Parent section.
///
/// This is a speed bump, not strong protection. A 4-6 digit PIN has too small
/// a keyspace for a hash to resist guessing; what protects it is the lockout
/// and that the hash sits in Keystore-encrypted storage. Clearing the app's
/// data resets it (see docs/adr/0001-on-device-catalog-no-backend.md).
class PinService {
  PinService({required this.store, DateTime Function()? now})
      : _now = now ?? DateTime.now;

  static const minLength = 4;
  static const maxLength = 6;
  static const attemptsBeforeLock = 5;
  static const baseLock = Duration(minutes: 5);
  static const maxLock = Duration(hours: 1);

  static const _saltBytes = 16;
  static const _byteValues = 256;
  // 5, 10, 20, 40 minutes, then capped by [maxLock]; the exponent is clamped
  // so it cannot overflow after many failures.
  static const _maxLockDoublings = 4;

  static const _hashKey = 'pin_hash';
  static const _saltKey = 'pin_salt';
  static const _failuresKey = 'pin_failures';
  static const _lockedUntilKey = 'pin_locked_until';
  static const _lastSeenKey = 'pin_last_seen';

  final SecretStore store;
  final DateTime Function() _now;

  /// Tail of the queue of operations: each reads and writes several keys, so
  /// they run one at a time.
  Future<void> _queue = Future.value();

  static bool isValidPin(String pin) =>
      RegExp('^[0-9]{$minLength,$maxLength}\$').hasMatch(pin);

  Future<bool> isSet() async => (await store.read(_hashKey)) != null;

  /// Sets the first PIN. Throws [StateError] if one already exists.
  Future<void> setPin(String pin) => _serialized(() async {
        if (await isSet()) throw StateError('PIN already set');
        await _store(pin);
      });

  Future<PinCheck> verify(String pin) => _serialized(() => _verify(pin));

  /// Changes the PIN after verifying [oldPin]. Returns the verify result;
  /// the PIN only changes when it is [PinStatus.ok].
  Future<PinCheck> changePin(String oldPin, String newPin) =>
      _serialized(() async {
        final check = await _verify(oldPin);
        if (check.status == PinStatus.ok) await _store(newPin);
        return check;
      });

  Future<PinCheck> _verify(String pin) async {
    final now = await _trustedNow();
    final locked = await _remainingLock(now);
    if (locked != null) return PinCheck(PinStatus.locked, lockedFor: locked);

    final salt = await store.read(_saltKey);
    final hash = await store.read(_hashKey);
    if (salt != null && hash != null && _hash(salt, pin) == hash) {
      await store.delete(_failuresKey);
      await store.delete(_lockedUntilKey);
      return const PinCheck(PinStatus.ok);
    }

    final failures =
        (int.tryParse(await store.read(_failuresKey) ?? '') ?? 0) + 1;
    await store.write(_failuresKey, '$failures');
    if (failures % attemptsBeforeLock == 0) {
      final doublings = min(failures ~/ attemptsBeforeLock - 1, _maxLockDoublings);
      final lock = [baseLock * pow(2, doublings).toInt(), maxLock]
          .reduce((a, b) => a < b ? a : b);
      await store.write(
        _lockedUntilKey,
        now.add(lock).millisecondsSinceEpoch.toString(),
      );
      return PinCheck(PinStatus.locked, lockedFor: lock);
    }
    return const PinCheck(PinStatus.wrong);
  }

  /// The wall clock, but never earlier than the last time we looked. Setting
  /// the device clock back therefore cannot shorten a lockout; the lock just
  /// lasts until the clock catches up again.
  Future<DateTime> _trustedNow() async {
    final wall = _now();
    final seen =
        int.tryParse(await store.read(_lastSeenKey) ?? '');
    final lastSeen =
        seen == null ? null : DateTime.fromMillisecondsSinceEpoch(seen);
    final trusted = (lastSeen != null && lastSeen.isAfter(wall)) ? lastSeen : wall;
    await store.write(_lastSeenKey, trusted.millisecondsSinceEpoch.toString());
    return trusted;
  }

  Future<Duration?> _remainingLock(DateTime now) async {
    final raw = await store.read(_lockedUntilKey);
    final until = int.tryParse(raw ?? '');
    if (until == null) return null;
    final left = DateTime.fromMillisecondsSinceEpoch(until).difference(now);
    return left > Duration.zero ? left : null;
  }

  Future<void> _store(String pin) async {
    if (!isValidPin(pin)) {
      throw ArgumentError('PIN must be $minLength-$maxLength digits');
    }
    final rnd = Random.secure();
    final salt = base64Url.encode(
      List.generate(_saltBytes, (_) => rnd.nextInt(_byteValues)),
    );
    await store.write(_saltKey, salt);
    await store.write(_hashKey, _hash(salt, pin));
  }

  String _hash(String salt, String pin) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}
