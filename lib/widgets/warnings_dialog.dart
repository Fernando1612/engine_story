// filepath: lib/widgets/warnings_dialog.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> showWarningsDialog(BuildContext context, {required List<String> warnings, String title = 'Advertencias de importación'}) async {
  if (warnings.isEmpty) return;
  await showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: warnings.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final w = warnings[index];
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2.0, right: 8.0),
                  child: Icon(Icons.warning_amber, color: Colors.amber),
                ),
                Expanded(child: SelectableText(w)),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            final text = warnings.join('\n');
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Advertencias copiadas al portapapeles')));
            }
          },
          child: const Text('Copiar'),
        ),
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK')),
      ],
    ),
  );
}

