import 'package:flutter/material.dart';

import '../../models/interaction.dart';
// Redirecciones a los nuevos módulos modulares
import 'interactions/page_interactions_sheet.dart' as sheets;
import 'interactions/interaction_editor.dart' as editors;

/// DEPRECATED: Usa create/interactions/page_interactions_sheet.dart
/// Conservado como compatibilidad hacia atrás.
@Deprecated('Usa create/interactions/page_interactions_sheet.dart')
Future<List<Interaction>?> showPageInteractionsEditor(BuildContext context, List<Interaction> current) {
  return sheets.showPageInteractionsEditor(context, current);
}

/// DEPRECATED: Usa create/interactions/interaction_editor.dart
/// Conservado como compatibilidad hacia atrás.
@Deprecated('Usa create/interactions/interaction_editor.dart')
Future<Interaction?> showInteractionEditor(BuildContext context, {Interaction? existing}) {
  return editors.showInteractionEditor(context, existing: existing);
}
