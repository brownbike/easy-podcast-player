import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/parent/pin_service.dart';
import 'parent_providers.dart';
import 'parent_screen.dart';
import 'pin_field.dart';

/// Asks for the PIN (or sets one on first visit), then opens [ParentScreen].
class ParentGateScreen extends ConsumerStatefulWidget {
  const ParentGateScreen({super.key});

  @override
  ConsumerState<ParentGateScreen> createState() => _ParentGateScreenState();
}

class _ParentGateScreenState extends ConsumerState<ParentGateScreen> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  bool? _isSet;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadIsSet();
  }

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _loadIsSet() async {
    try {
      final isSet = await ref.read(pinServiceProvider).isSet();
      if (mounted) setState(() => _isSet = isSet);
    } catch (_) {
      if (mounted) setState(() => _error = pinStorageMessage);
    }
  }

  void _open() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const ParentScreen()),
    );
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final opened = await (_isSet == false ? _setPin() : _verify());
      if (opened && mounted) _open();
    } catch (_) {
      if (mounted) setState(() => _error = pinStorageMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Returns true when the Parent section should open.
  Future<bool> _setPin() async {
    if (!PinService.isValidPin(_pin.text)) {
      setState(() => _error = pinLengthMessage);
      return false;
    }
    if (_pin.text != _confirm.text) {
      setState(() => _error = 'The PINs do not match.');
      return false;
    }
    await ref.read(pinServiceProvider).setPin(_pin.text);
    return true;
  }

  Future<bool> _verify() async {
    final check = await ref.read(pinServiceProvider).verify(_pin.text);
    if (!mounted) return false;
    final message = pinCheckMessage(check);
    if (message != null) {
      setState(() {
        _error = message;
        _pin.clear();
      });
    }
    return message == null;
  }

  @override
  Widget build(BuildContext context) {
    final setting = _isSet == false;
    return Scaffold(
      appBar: AppBar(title: const Text('Parent')),
      body: _isSet == null ? _loading(context) : _form(context, setting),
    );
  }

  Widget _loading(BuildContext context) {
    if (_error == null) return const Center(child: CircularProgressIndicator());
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                setState(() => _error = null);
                _loadIsSet();
              },
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(BuildContext context, bool setting) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(setting ? 'Choose a PIN' : 'Enter PIN',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          PinField(controller: _pin, label: 'PIN'),
          if (setting) ...[
            const SizedBox(height: 12),
            PinField(controller: _confirm, label: 'Confirm PIN'),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(setting ? 'Set PIN' : 'Unlock'),
          ),
        ],
      ),
    );
  }
}
