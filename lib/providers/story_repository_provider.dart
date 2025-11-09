// filepath: lib/providers/story_repository_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../repositories/story_repository.dart';
import '../repositories/file_story_repository.dart';

final storyRepositoryProvider = Provider<StoryRepository>((ref) {
  return FileStoryRepository();
});

