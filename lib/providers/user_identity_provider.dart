// filepath: lib/providers/user_identity_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/user_identity_service.dart';

final userIdentityServiceProvider = Provider<UserIdentityService>((ref) => const UserIdentityService());

final userIdentityFutureProvider = FutureProvider<UserIdentity>((ref) async {
  final svc = ref.read(userIdentityServiceProvider);
  return await svc.getOrCreateIdentity();
});

