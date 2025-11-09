import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/story_model.dart';
import '../services/db_service.dart';
import 'story_repository_provider.dart';

final dbServiceProvider = Provider<DBService>((ref) => DBService());

final storiesNotifierProvider = AsyncNotifierProvider<StoriesNotifier, List<Story>>(StoriesNotifier.new);

class StoriesNotifier extends AsyncNotifier<List<Story>> {
  late final DBService _db;

  @override
  FutureOr<List<Story>> build() async {
    _db = ref.read(dbServiceProvider);
    return await _db.getAllStories();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _db.getAllStories());
  }

  Future<void> addStory(Story story) async {
    await _db.insertStory(story);
    await load();
  }

  Future<void> updateStory(Story story) async {
    await _db.updateStory(story);
    await load();
  }

  Future<void> deleteStory(String id) async {
    // 1) Borrar de la base de datos
    await _db.deleteStory(id);
    // 2) Borrar carpeta y artefactos en disco (tolerante a fallos)
    try {
      final repo = ref.read(storyRepositoryProvider);
      await repo.deleteStoryFiles(id);
    } catch (_) {}
    // 3) Recargar lista
    await load();
  }

  Future<String?> exportJson(String id) async {
    return await _db.exportStoryJson(id);
  }

  Future<void> importJson(String jsonStr) async {
    await _db.importStoryJson(jsonStr);
    await load();
  }

  // Reading progress passthrough
  Future<int> getLastPageIndex(String storyId) async {
    return await _db.getLastPageIndex(storyId);
  }

  Future<void> setLastPageIndex(String storyId, int index) async {
    await _db.setLastPageIndex(storyId, index);
  }
}
