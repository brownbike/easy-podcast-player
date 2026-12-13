import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/parent/pin_service.dart';

/// Throws unless overridden, like the other injected services.
final pinServiceProvider = Provider<PinService>((ref) {
  throw UnimplementedError('pinServiceProvider must be overridden');
});
