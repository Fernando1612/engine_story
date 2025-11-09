import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'page_model.dart';

const _uuid = Uuid();

class Story {
  final String id;
  final String title;
  final DateTime createdAt;
  final List<PageModel> pages;
  // Nuevos metadatos
  final String genre;
  final String subGenre;
  final List<String> tags; // máx. 5

  static List<String> sanitizeTags(Iterable<String> input, {int max = 5}) {
    final out = <String>[];
    final seen = <String>{};
    for (var raw in input) {
      var s = (raw).trim();
      if (s.isEmpty) continue;
      // comparar en minúsculas para unicidad, pero preservar capitalización del usuario
      final key = s.toLowerCase();
      if (seen.contains(key)) continue;
      seen.add(key);
      out.add(s);
      if (out.length >= max) break;
    }
    return out;
  }

  Story({String? id, required this.title, DateTime? createdAt, List<PageModel>? pages, String? genre, String? subGenre, List<String>? tags})
      : id = id ?? _uuid.v4(),
        createdAt = createdAt ?? DateTime.now(),
        pages = pages ?? [],
        genre = genre ?? '',
        subGenre = subGenre ?? '',
        tags = sanitizeTags(tags ?? const []);

  Story copyWith({String? id, String? title, DateTime? createdAt, List<PageModel>? pages, String? genre, String? subGenre, List<String>? tags}) {
    return Story(
      id: id ?? this.id,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      pages: pages ?? List<PageModel>.from(this.pages),
      genre: genre ?? this.genre,
      subGenre: subGenre ?? this.subGenre,
      tags: tags != null ? sanitizeTags(tags) : List<String>.from(this.tags),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'pages': jsonEncode(pages.map((p) => p.toMap()).toList()),
        'genre': genre,
        'subGenre': subGenre,
        'tags': jsonEncode(tags),
      };

  factory Story.fromMap(Map<String, dynamic> map) {
    List<PageModel> pages = [];
    final raw = map['pages'];
    if (raw is String && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List;
        pages = list.map((e) => PageModel.fromMap(Map<String, dynamic>.from(e))).toList();
      } catch (_) {
        pages = [];
      }
    }

    // Compatibilidad: genre/subGenre/tags pueden no existir
    String genre = '';
    String subGenre = '';
    List<String> tags = const [];

    final g = map['genre'];
    if (g is String) genre = g;
    final sg = map['subGenre'];
    if (sg is String) subGenre = sg;

    final t = map['tags'];
    if (t is String && t.isNotEmpty) {
      try {
        final list = (jsonDecode(t) as List).map((e) => e.toString()).toList();
        tags = list;
      } catch (_) {
        // Si viniera como CSV:
        tags = t.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      }
    } else if (t is List) {
      tags = t.map((e) => e.toString()).toList();
    }

    return Story(
      id: map['id'] as String?,
      title: map['title'] as String? ?? 'Untitled',
      createdAt: DateTime.fromMillisecondsSinceEpoch((map['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch),
      pages: pages,
      genre: genre,
      subGenre: subGenre,
      tags: sanitizeTags(tags),
    );
  }

  factory Story.fromJson(String source) => Story.fromMap(jsonDecode(source));

  String toJson() => jsonEncode(toMap());
}
