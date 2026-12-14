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
/// and that the hash sits in Keystore-encrypted storage. The lockout uses the
/// device clock, so setting the clock forward ends it early, and setting it
/// back never locks for longer than [maxLock]. Clearing the
/// app's data resets everything (see
/// docs/adr/0001-on-device-catalog-no-backend.md).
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
  static const _failuresKey = 'pin_failures';
  static const _lockedUntilKey = 'pin_locked_until';

  final SecretStore store;
  final DateTime Function() _now;

  /// Tail of the queue of operations: each reads and writes several keys, so
  /// they run one at a time.
  Future<void> _queue = Future.value();

  static bool isValidPin(String pin) =>
      RegExp('^[0-9]{$minLength,$maxLength}\$').hasMatch(pin);

  /// A value without the `salt:hash` shape (left by an older build) counts
  /// as no PIN, so the Parent can set a new one.
  Future<bool> isSet() async =>
      (await store.read(_hashKey))?.contains(':') ?? false;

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
    final now = _now();
    final locked = await _remainingLock(now);
    if (locked != null) return PinCheck(PinStatus.locked, lockedFor: locked);

    if (_matches(await store.read(_hashKey), pin)) {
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

  Future<Duration?> _remainingLock(DateTime now) async {
    final raw = await store.read(_lockedUntilKey);
    final until = int.tryParse(raw ?? '');
    if (until == null) return null;
    final left = DateTime.fromMillisecondsSinceEpoch(until).difference(now);
    if (left <= Duration.zero) return null;
    // The clock is not trusted in either direction: a lock written while the
    // clock was set back must not outlast the longest lock we ever apply.
    return left > maxLock ? maxLock : left;
  }

  Future<void> _store(String pin) async {
    if (!isValidPin(pin)) {
      throw ArgumentError('PIN must be $minLength-$maxLength digits');
    }
    final rnd = Random.secure();
    final salt = base64Url.encode(
      List.generate(_saltBytes, (_) => rnd.nextInt(_byteValues)),
    );
    // Salt and hash share one value, so a failed write can never leave a
    // new salt next to an old hash.
    await store.write(_hashKey, '$salt:${_hash(salt, pin)}');
  }

  bool _matches(String? stored, String pin) {
    final parts = stored?.split(':');
    return parts != null &&
        parts.length == 2 &&
        _sameText(_hash(parts[0], pin), parts[1]);
  }

  /// Compares without stopping at the first difference.
  bool _sameText(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  String _hash(String salt, String pin) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}
