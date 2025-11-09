// filepath: lib/providers/publish_service_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/publish_service.dart';

final publishServiceProvider = Provider<PublishService>((ref) => PublishService(ref));

