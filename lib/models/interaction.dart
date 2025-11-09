import 'dart:convert';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class Interaction {
  final String id;
  /// legacy: type examples: "vibrate", "flash", "play_sound", "gyro", "none"
  final String type;
  /// trigger examples: 'onTap','onLongPress','onSwipe','onTimer','onEnter','onTilt','onVoiceCommand','none'
  final String trigger;
  /// action examples: 'goToPage','playSound','showText','setVariable','none'
  final String action;
  /// params contains arbitrary data needed by the trigger (e.g. duration, direction)
  final Map<String, dynamic> params;
  /// actionParams contains arbitrary data needed by the action (e.g. pageIndex, path, text)
  final Map<String, dynamic> actionParams;
  /// optional condition expression (simple string) e.g. 'coins >= 3'
  final String? condition;

  Interaction({
    String? id,
    required this.type,
    String? trigger,
    String? action,
    Map<String, dynamic>? params,
    Map<String, dynamic>? actionParams,
    this.condition,
  })  : id = id ?? _uuid.v4(),
        trigger = trigger ?? 'none',
        action = action ?? 'none',
        params = params ?? {},
        actionParams = actionParams ?? {};

  Interaction copyWith({
    String? id,
    String? type,
    String? trigger,
    String? action,
    Map<String, dynamic>? params,
    Map<String, dynamic>? actionParams,
    String? condition,
  }) {
    return Interaction(
      id: id ?? this.id,
      type: type ?? this.type,
      trigger: trigger ?? this.trigger,
      action: action ?? this.action,
      params: params ?? Map<String, dynamic>.from(this.params),
      actionParams: actionParams ?? Map<String, dynamic>.from(this.actionParams),
      condition: condition ?? this.condition,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'type': type,
        'trigger': trigger,
        'action': action,
        // store maps as JSON strings to match existing DB behavior
        'params': jsonEncode(params),
        'actionParams': jsonEncode(actionParams),
        'condition': condition,
      };

  factory Interaction.fromMap(Map<String, dynamic> map) {
    // params
    final rawParams = map['params'];
    Map<String, dynamic> paramsMap = {};
    if (rawParams is String && rawParams.isNotEmpty) {
      try {
        paramsMap = Map<String, dynamic>.from(jsonDecode(rawParams));
      } catch (_) {
        paramsMap = {};
      }
    } else if (rawParams is Map) {
      paramsMap = Map<String, dynamic>.from(rawParams);
    }

    // actionParams
    final rawActionParams = map['actionParams'];
    Map<String, dynamic> actionParamsMap = {};
    if (rawActionParams is String && rawActionParams.isNotEmpty) {
      try {
        actionParamsMap = Map<String, dynamic>.from(jsonDecode(rawActionParams));
      } catch (_) {
        actionParamsMap = {};
      }
    } else if (rawActionParams is Map) {
      actionParamsMap = Map<String, dynamic>.from(rawActionParams);
    }

    return Interaction(
      id: map['id'] as String?,
      type: map['type'] as String? ?? 'none',
      trigger: map['trigger'] as String? ?? 'none',
      action: map['action'] as String? ?? 'none',
      params: paramsMap,
      actionParams: actionParamsMap,
      condition: map['condition'] as String?,
    );
  }

  factory Interaction.fromJson(String source) => Interaction.fromMap(jsonDecode(source));

  String toJson() => jsonEncode(toMap());
}
