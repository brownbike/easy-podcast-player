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

class InMemorySecretStore implements SecretStore {
  final _map = <String, String>{};
  @override
  Future<String?> read(String key) async => _map[key];
  @override
  Future<void> write(String key, String value) async => _map[key] = value;
  @override
  Future<void> delete(String key) async => _map.remove(key);
}

enum PinStatus { ok, wrong, locked }

class PinCheck {
  const PinCheck(this.status, {this.lockedFor});
  final PinStatus status;

  /// How long until another attempt is allowed. Set when [status] is locked.
  final Duration? lockedFor;
}

/// Guards the Parent section. Stores only a salted hash of the PIN.
///
/// The PIN stops casual changes by the listener; clearing the app's data
/// resets it (see docs/adr/0001-on-device-catalog-no-backend.md).
class PinService {
  PinService({required this.store, DateTime Function()? now})
      : _now = now ?? DateTime.now;

  static const minLength = 4;
  static const maxLength = 6;
  static const attemptsBeforeLock = 5;
  static const baseLock = Duration(minutes: 5);
  static const maxLock = Duration(hours: 1);

  static const _hashKey = 'pin_hash';
  static const _saltKey = 'pin_salt';
  static const _failuresKey = 'pin_failures';
  static const _lockedUntilKey = 'pin_locked_until';

  final SecretStore store;
  final DateTime Function() _now;

  static bool isValidPin(String pin) =>
      RegExp('^[0-9]{$minLength,$maxLength}\$').hasMatch(pin);

  Future<bool> isSet() async => (await store.read(_hashKey)) != null;

  /// Sets the first PIN. Throws [StateError] if one already exists.
  Future<void> setPin(String pin) async {
    if (await isSet()) throw StateError('PIN already set');
    await _store(pin);
  }

  Future<PinCheck> verify(String pin) async {
    final locked = await _remainingLock();
    if (locked != null) return PinCheck(PinStatus.locked, lockedFor: locked);

    final salt = await store.read(_saltKey);
    final hash = await store.read(_hashKey);
    if (salt != null && hash != null && _hash(salt, pin) == hash) {
      await store.delete(_failuresKey);
      await store.delete(_lockedUntilKey);
      return const PinCheck(PinStatus.ok);
    }

    final failures = (int.tryParse(await store.read(_failuresKey) ?? '') ?? 0) + 1;
    await store.write(_failuresKey, '$failures');
    if (failures % attemptsBeforeLock == 0) {
      final batches = failures ~/ attemptsBeforeLock;
      var lock = baseLock * pow(2, batches - 1).toInt();
      if (lock > maxLock) lock = maxLock;
      await store.write(
        _lockedUntilKey,
        _now().add(lock).millisecondsSinceEpoch.toString(),
      );
      return PinCheck(PinStatus.locked, lockedFor: lock);
    }
    return const PinCheck(PinStatus.wrong);
  }

  /// Changes the PIN after verifying [oldPin]. Returns the verify result;
  /// the PIN only changes when it is [PinStatus.ok].
  Future<PinCheck> changePin(String oldPin, String newPin) async {
    final check = await verify(oldPin);
    if (check.status == PinStatus.ok) await _store(newPin);
    return check;
  }

  Future<Duration?> _remainingLock() async {
    final raw = await store.read(_lockedUntilKey);
    final until = int.tryParse(raw ?? '');
    if (until == null) return null;
    final left = DateTime.fromMillisecondsSinceEpoch(until).difference(_now());
    return left > Duration.zero ? left : null;
  }

  Future<void> _store(String pin) async {
    if (!isValidPin(pin)) {
      throw ArgumentError('PIN must be $minLength-$maxLength digits');
    }
    final rnd = Random.secure();
    final salt = base64Url.encode(List.generate(16, (_) => rnd.nextInt(256)));
    await store.write(_saltKey, salt);
    await store.write(_hashKey, _hash(salt, pin));
  }

  String _hash(String salt, String pin) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();
}
