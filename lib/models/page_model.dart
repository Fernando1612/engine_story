import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'interaction.dart';

const _uuid = Uuid();

class Bubble {
  final String id;
  final String text;
  final double x; // relative [0..1]
  final double y; // relative [0..1]

  Bubble({String? id, required this.text, required this.x, required this.y}) : id = id ?? _uuid.v4();

  Map<String, dynamic> toMap() => {
        'id': id,
        'text': text,
        'x': x,
        'y': y,
      };

  factory Bubble.fromMap(Map<String, dynamic> map) => Bubble(
        id: map['id'] as String?,
        text: map['text'] as String? ?? '',
        x: (map['x'] as num?)?.toDouble() ?? 0.0,
        y: (map['y'] as num?)?.toDouble() ?? 0.0,
      );
}

class PageModel {
  final String id;
  final String? mediaPath; // local path to image/gif/video
  final String? mediaType; // 'image' | 'gif' | 'video'
  final String text;
  final List<Bubble> bubbles;
  final List<Interaction> interactions;

  PageModel({String? id, this.mediaPath, this.mediaType, String? text, List<Bubble>? bubbles, List<Interaction>? interactions})
      : id = id ?? _uuid.v4(),
        text = text ?? '',
        bubbles = bubbles ?? [],
        interactions = interactions ?? [];

  PageModel copyWith({String? id, String? mediaPath, String? mediaType, String? text, List<Bubble>? bubbles, List<Interaction>? interactions}) {
    return PageModel(
      id: id ?? this.id,
      mediaPath: mediaPath ?? this.mediaPath,
      mediaType: mediaType ?? this.mediaType,
      text: text ?? this.text,
      bubbles: bubbles ?? List<Bubble>.from(this.bubbles),
      interactions: interactions ?? List<Interaction>.from(this.interactions),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'mediaPath': mediaPath,
        'mediaType': mediaType,
        'text': text,
        'bubbles': jsonEncode(bubbles.map((b) => b.toMap()).toList()),
        'interactions': jsonEncode(interactions.map((i) => i.toMap()).toList()),
      };

  factory PageModel.fromMap(Map<String, dynamic> map) {
    List<Bubble> bubbles = [];
    List<Interaction> interactions = [];

    final rawB = map['bubbles'];
    if (rawB is String && rawB.isNotEmpty) {
      try {
        final list = jsonDecode(rawB) as List;
        bubbles = list.map((e) => Bubble.fromMap(Map<String, dynamic>.from(e))).toList();
      } catch (_) {
        bubbles = [];
      }
    }

    final rawI = map['interactions'];
    if (rawI is String && rawI.isNotEmpty) {
      try {
        final list = jsonDecode(rawI) as List;
        interactions = list.map((e) => Interaction.fromMap(Map<String, dynamic>.from(e))).toList();
      } catch (_) {
        interactions = [];
      }
    }

    return PageModel(
      id: map['id'] as String?,
      mediaPath: map['mediaPath'] as String?,
      mediaType: map['mediaType'] as String?,
      text: map['text'] as String? ?? '',
      bubbles: bubbles,
      interactions: interactions,
    );
  }

  factory PageModel.fromJson(String source) => PageModel.fromMap(jsonDecode(source));

  String toJson() => jsonEncode(toMap());
}
