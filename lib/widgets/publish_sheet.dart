// filepath: lib/widgets/publish_sheet.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../providers/sheet_service_provider.dart';
import '../providers/user_identity_provider.dart';

class PublishSheet extends ConsumerStatefulWidget {
  final String storyId;
  final String title;
  final String synopsis;
  const PublishSheet({super.key, required this.storyId, required this.title, required this.synopsis});

  @override
  ConsumerState<PublishSheet> createState() => _PublishSheetState();
}

class _PublishSheetState extends ConsumerState<PublishSheet> {
  final _formKey = GlobalKey<FormState>();
  final _urlCtrl = TextEditingController();
  final _coverCtrl = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _normalizedPreview;

  @override
  void dispose() {
    _urlCtrl.dispose();
    _coverCtrl.dispose();
    super.dispose();
  }

  bool _isLikelyImageUrl(String v) {
    final s = v.trim().toLowerCase();
    if (s.isEmpty) return false;
    final uri = Uri.tryParse(s);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https')) || (uri.host).isEmpty) return false;
    // Extensiones comunes
    final exts = ['.jpg', '.jpeg', '.png', '.webp', '.gif'];
    if (exts.any((e) => s.endsWith(e))) return true;
    // Hosts conocidos con enlaces compartidos (podrían no terminar en extensión)
    if (s.contains('drive.google.com') || s.contains('dropbox.com') || s.contains('imgur.com') || s.contains('cloudinary.com')) return true;
    return false;
  }

  Future<void> _onPublish() async {
    final svc = ref.read(sheetServiceProvider);
    final rawUrl = _urlCtrl.text.trim();
    final coverUrl = _coverCtrl.text.trim().isEmpty ? null : _coverCtrl.text.trim();
    setState(() {
      _error = null;
    });
    final normalized = svc.normalizeDownloadUrl(rawUrl);
    // Guardar preview
    setState(() => _normalizedPreview = normalized);

    if (!svc.isValidDownloadUrl(rawUrl)) {
      setState(() => _error = 'Enlace de descarga no válido. Debe ser http/https y apuntar a un .zip o enlace directo de Drive/Dropbox/OneDrive.');
      return;
    }
    // Validación de cover opcional
    if (coverUrl != null && !_isLikelyImageUrl(coverUrl)) {
      setState(() => _error = 'Cover URL no parece una imagen válida (http/https, .jpg/.png/.webp/.gif o enlaces de Drive/Dropbox/Cloudinary/Imgur).');
      return;
    }

    setState(() => _busy = true);
    try {
      final head = await svc.headValidateUrl(normalized);
      if (!head.$1) {
        setState(() => _error = head.$2 ?? 'No se pudo validar el enlace');
        return;
      }
      // Advertencia opcional
      if (head.$2 != null) {
        setState(() => _error = null);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(head.$2!)));
      }

      // Obtener identidad para asignar ownerId
      final identity = await ref.read(userIdentityServiceProvider).getOrCreateIdentity();

      // Intentar upsert por storyId (si existe, incrementa versión)
      final res = await svc.upsertRowByStoryId(
        storyId: widget.storyId,
        title: widget.title,
        synopsis: widget.synopsis,
        downloadUrl: normalized,
        coverUrl: coverUrl,
        ownerId: identity.userId,
      );

      if ((res['status'] as String?) == 'SUCCESS') {
        if (mounted) Navigator.of(context).pop(true);
      } else {
        setState(() => _error = (res['message'] as String?) ?? 'No se pudo publicar');
      }
    } catch (e) {
      setState(() => _error = 'Error al publicar: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Publicar historia', style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(widget.title, style: theme.textTheme.titleMedium),
                if (widget.synopsis.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4.0),
                    child: Text(
                      widget.synopsis,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.textTheme.bodySmall?.color),
                    ),
                  ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _urlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Enlace de descarga (.zip) — público',
                    hintText: 'https://...',
                    prefixIcon: Icon(Icons.link),
                  ),
                  enabled: !_busy,
                  keyboardType: TextInputType.url,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.isEmpty) return 'Pega un enlace válido';
                    if (!ref.read(sheetServiceProvider).isValidDownloadUrl(text)) return 'Formato de enlace no reconocido';
                    return null;
                  },
                  onChanged: (v) {
                    final svc = ref.read(sheetServiceProvider);
                    try {
                      setState(() => _normalizedPreview = svc.normalizeDownloadUrl(v));
                    } catch (_) {
                      setState(() => _normalizedPreview = null);
                    }
                  },
                ),
                if (_normalizedPreview != null) ...[
                  const SizedBox(height: 8),
                  Text('URL normalizada: '),
                  SelectableText(_normalizedPreview!),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _coverCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Cover URL (opcional)',
                    hintText: 'https://... (jpg/png/webp/gif)',
                    prefixIcon: Icon(Icons.image),
                  ),
                  enabled: !_busy,
                  keyboardType: TextInputType.url,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.isEmpty) return null; // opcional
                    if (!_isLikelyImageUrl(text)) return 'URL de imagen no válida';
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                if (_coverCtrl.text.trim().isNotEmpty)
                  SizedBox(
                    height: 96,
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: CachedNetworkImage(
                            imageUrl: _coverCtrl.text.trim(),
                            width: 88,
                            height: 88,
                            fit: BoxFit.cover,
                            placeholder: (context, url) => Container(
                              width: 88,
                              height: 88,
                              alignment: Alignment.center,
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                            ),
                            errorWidget: (context, url, error) => Container(
                              width: 88,
                              height: 88,
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const Icon(Icons.broken_image),
                            ),
                            fadeInDuration: const Duration(milliseconds: 200),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text('Previsualización de portada', style: theme.textTheme.bodySmall)),
                      ],
                    ),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                        child: const Text('Cancelar'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _busy
                            ? null
                            : () async {
                                if (!(_formKey.currentState?.validate() ?? false)) return;
                                await _onPublish();
                              },
                        icon: _busy
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.cloud_upload),
                        label: Text(_busy ? 'Publicando…' : 'Publicar'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool?> showPublishSheet(BuildContext context, {required String storyId, required String title, required String synopsis}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: PublishSheet(storyId: storyId, title: title, synopsis: synopsis),
    ),
  );
}
