// filepath: lib/providers/import_service_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/import_service.dart';
import '../providers/story_repository_provider.dart';
import '../providers/stories_provider.dart';

final importServiceProvider = Provider<ImportService>((ref) {
  final repo = ref.read(storyRepositoryProvider);
  final db = ref.read(dbServiceProvider);
  return ImportService(repo: repo, db: db);
});

