// filepath: lib/models/story_manifest.dart
class StoryManifest {
  final String id;
  final String title;
  final String? synopsis;
  final String? cover; // ruta relativa dentro de la carpeta de la historia (p.ej. 'cover.jpg')
  final DateTime createdAt;
  final DateTime updatedAt;

  const StoryManifest({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.synopsis,
    this.cover,
  });

  StoryManifest copyWith({
    String? title,
    String? synopsis,
    String? cover,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return StoryManifest(
      id: id,
      title: title ?? this.title,
      synopsis: synopsis ?? this.synopsis,
      cover: cover ?? this.cover,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'synopsis': synopsis,
        'cover': cover,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory StoryManifest.fromMap(Map<String, dynamic> map) {
    return StoryManifest(
      id: map['id'] as String,
      title: map['title'] as String? ?? 'Untitled',
      synopsis: map['synopsis'] as String?,
      cover: map['cover'] as String?,
      createdAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(map['updatedAt'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

