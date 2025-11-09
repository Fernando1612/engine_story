// filepath: lib/models/published_story.dart
class PublishedStory {
  final String storyId;
  final String title;
  final String synopsis;
  final String downloadUrl;
  final DateTime createdAt;
  final String? coverUrl;
  // Nuevos metadatos
  final String genre;
  final String subGenre;
  final List<String> tags;

  const PublishedStory({
    required this.storyId,
    required this.title,
    required this.synopsis,
    required this.downloadUrl,
    required this.createdAt,
    this.coverUrl,
    this.genre = '',
    this.subGenre = '',
    this.tags = const [],
  });
}
