import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/parent/pin_service.dart';
import 'parent_providers.dart';
import 'parent_screen.dart';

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
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.read(pinServiceProvider).isSet().then((v) {
      if (mounted) setState(() => _isSet = v);
    });
  }

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _open() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const ParentScreen()),
    );
  }

  Future<void> _submit() async {
    final service = ref.read(pinServiceProvider);
    if (_isSet == false) {
      if (!PinService.isValidPin(_pin.text)) {
        setState(() => _error = 'Use ${PinService.minLength}-${PinService.maxLength} digits.');
        return;
      }
      if (_pin.text != _confirm.text) {
        setState(() => _error = 'The PINs do not match.');
        return;
      }
      await service.setPin(_pin.text);
      if (mounted) _open();
      return;
    }
    final check = await service.verify(_pin.text);
    if (!mounted) return;
    switch (check.status) {
      case PinStatus.ok:
        _open();
      case PinStatus.wrong:
        setState(() {
          _error = 'Wrong PIN.';
          _pin.clear();
        });
      case PinStatus.locked:
        final mins = (check.lockedFor!.inSeconds / 60).ceil();
        setState(() {
          _error = 'Too many tries. Try again in $mins min.';
          _pin.clear();
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final setting = _isSet == false;
    return Scaffold(
      appBar: AppBar(title: const Text('Parent')),
      body: _isSet == null
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(setting ? 'Choose a PIN' : 'Enter PIN',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  _PinField(controller: _pin, label: 'PIN'),
                  if (setting) ...[
                    const SizedBox(height: 12),
                    _PinField(controller: _confirm, label: 'Confirm PIN'),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!,
                        style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _submit,
                    child: Text(setting ? 'Set PIN' : 'Unlock'),
                  ),
                ],
              ),
            ),
    );
  }
}

class _PinField extends StatelessWidget {
  const _PinField({required this.controller, required this.label});
  final TextEditingController controller;
  final String label;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: true,
      keyboardType: TextInputType.number,
      maxLength: PinService.maxLength,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(labelText: label, counterText: ''),
    );
  }
}
