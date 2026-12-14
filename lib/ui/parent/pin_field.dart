import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/parent/pin_service.dart';

/// A masked, digits-only field for entering a PIN.
class PinField extends StatelessWidget {
  const PinField({super.key, required this.controller, required this.label});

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

/// The text shown for a failed [PinCheck]; null when it succeeded.
String? pinCheckMessage(PinCheck check) {
  switch (check.status) {
    case PinStatus.ok:
      return null;
    case PinStatus.wrong:
      return 'Wrong PIN.';
    case PinStatus.locked:
      final minutes = (check.lockedFor!.inSeconds / 60).ceil();
      return 'Too many tries. Try again in $minutes min.';
  }
}

const pinLengthMessage =
    'Use ${PinService.minLength}-${PinService.maxLength} digits.';
const pinStorageMessage = "Couldn't open secure storage. Try again.";
