// filepath: lib/screens/explore_screen.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../models/published_story.dart';
import '../providers/sheet_service_provider.dart';
import '../providers/stories_provider.dart';
import '../providers/import_service_provider.dart';
import '../services/import_service.dart';
import '../widgets/warnings_dialog.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  List<PublishedStory> _items = [];
  String? _error;
  bool _loading = false;

  // Filtros
  String _selectedGenre = 'Todos';
  String _selectedSubGenre = 'Todos';
  final Set<String> _selectedTags = {};

  static const int _maxDownloadBytes = 200 * 1024 * 1024; // 200 MB
  static const Duration _downloadTimeout = Duration(seconds: 30);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final svc = ref.read(sheetServiceProvider);
      final res = await svc.readData();
      if (res['status'] != 'SUCCESS') {
        throw Exception(res['message'] ?? 'No se pudo leer el catálogo');
      }
      final List<dynamic> columns = (res['columns'] as List<dynamic>? ?? []).toList();
      final Map<String, int> idx = {};
      for (int i = 0; i < columns.length; i++) {
        final key = (columns[i] as String).trim();
        idx[key] = i;
      }

      int iCreatedAt = idx['createdAt'] ?? -1;
      int iStoryId = idx['storyId'] ?? -1;
      int iTitle = idx['title'] ?? -1;
      int iSynopsis = idx['synopsis'] ?? -1;
      int iDownloadUrl = idx['downloadUrl'] ?? -1;
      int iCoverUrl = idx['coverUrl'] ?? -1;
      int iGenre = idx['genre'] ?? -1;
      int iSubGenre = idx['subGenre'] ?? -1;
      int iTags = idx['tags'] ?? -1;

      final List<dynamic> rows = (res['data'] as List<dynamic>? ?? []).toList();
      final List<PublishedStory> parsed = [];
      for (final r in rows) {
        if (r is! List) continue;
        try {
          final createdAtStr = iCreatedAt >= 0 && iCreatedAt < r.length ? (r[iCreatedAt] as String? ?? '') : '';
          final createdAt = DateTime.tryParse(createdAtStr) ?? DateTime.now();
          final storyId = iStoryId >= 0 && iStoryId < r.length ? (r[iStoryId] as String? ?? '') : '';
          final title = iTitle >= 0 && iTitle < r.length ? (r[iTitle] as String? ?? 'Sin título') : 'Sin título';
          final synopsis = iSynopsis >= 0 && iSynopsis < r.length ? (r[iSynopsis] as String? ?? '') : '';
          final downloadUrl = iDownloadUrl >= 0 && iDownloadUrl < r.length ? (r[iDownloadUrl] as String? ?? '') : '';
          final coverUrl = iCoverUrl >= 0 && iCoverUrl < r.length ? (r[iCoverUrl] as String?) : null;
          final genre = iGenre >= 0 && iGenre < r.length ? ((r[iGenre] as String?) ?? '') : '';
          final subGenre = iSubGenre >= 0 && iSubGenre < r.length ? ((r[iSubGenre] as String?) ?? '') : '';
          final rawTags = iTags >= 0 && iTags < r.length ? ((r[iTags] as String?) ?? '') : '';
          final tags = rawTags
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
          if (downloadUrl.isEmpty || storyId.isEmpty) continue;
          parsed.add(PublishedStory(
            storyId: storyId,
            title: title,
            synopsis: synopsis,
            downloadUrl: downloadUrl,
            createdAt: createdAt.toLocal(),
            coverUrl: (coverUrl != null && coverUrl.trim().isNotEmpty) ? coverUrl : null,
            genre: genre,
            subGenre: subGenre,
            tags: tags,
          ));
        } catch (_) {
          // ignorar fila inválida
        }
      }

      setState(() {
        _items = parsed;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
      });
    } finally {
      setState(() {
        _loading = false;
      });
    }
  }

  String _formatDate(DateTime dt) {
    // Formato corto: 26 Oct 2025
    final months = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
    final day = dt.day.toString().padLeft(2, '0');
    final mon = months[dt.month - 1];
    final year = dt.year.toString();
    return '$day $mon $year';
  }

  Future<File> _downloadZipToTemp(String url) async {
    final docs = await getApplicationDocumentsDirectory();
    final tmpDir = Directory(p.join(docs.path, 'tmp'));
    await tmpDir.create(recursive: true);
    final outPath = p.join(tmpDir.path, 'download_${DateTime.now().millisecondsSinceEpoch}.zip');
    final outFile = File(outPath);

    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(url));
      final resp = await client.send(req).timeout(_downloadTimeout);
      if (resp.statusCode >= 400) {
        throw Exception('HTTP ${resp.statusCode} al descargar');
      }
      int received = 0;
      final sink = outFile.openWrite();
      await for (final chunk in resp.stream.timeout(_downloadTimeout)) {
        received += chunk.length;
        if (received > _maxDownloadBytes) {
          sink.close();
          try { await outFile.delete(); } catch (_) {}
          throw Exception('El archivo supera el límite de 200 MB');
        }
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();
      return outFile;
    } finally {
      client.close();
    }
  }

  Future<void> _importFromUrl(PublishedStory item) async {
    final sheet = ref.read(sheetServiceProvider);
    // Normalizar URL antes de cualquier chequeo/descarga
    final normalizedUrl = sheet.normalizeDownloadUrl(item.downloadUrl);

    // Validación previa opcional with HEAD
    final head = await sheet.headValidateUrl(normalizedUrl);
    if (!head.$1) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(head.$2 ?? 'No se pudo validar el enlace')));
      return;
    }

    // Si hay advertencia, mostrarla pero continuar (p. ej. Google Drive)
    if (head.$2 != null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(head.$2!)));
    }

    // Si ya existe, ofrecer estrategia
    ConflictStrategy strategy = ConflictStrategy.keepRename; // por defecto
    final exists = await ref.read(dbServiceProvider).getStoryById(item.storyId);
    if (exists != null) {
      if (!mounted) return;
      final sel = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Historia existente'),
          content: const Text('Ya tienes una historia con el mismo ID. ¿Qué deseas hacer?'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop('skip'), child: const Text('Omitir')),
            TextButton(onPressed: () => Navigator.of(ctx).pop('rename'), child: const Text('Mantener y renombrar')),
            ElevatedButton(onPressed: () => Navigator.of(ctx).pop('overwrite'), child: const Text('Sobrescribir')),
          ],
        ),
      );
      if (sel == 'skip') return;
      if (sel == 'overwrite') strategy = ConflictStrategy.overwrite;
      if (sel == 'rename') strategy = ConflictStrategy.keepRename;
    }

    // Progreso
    if (!mounted) return;
    showDialog(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
    File? zip; late final ImportResult res;
    try {
      zip = await _downloadZipToTemp(normalizedUrl);
      final importer = ref.read(importServiceProvider);
      res = await importer.importZip(zip.path, strategy: strategy);
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al importar: $e')));
      }
      return;
    } finally {
      try { if (zip != null && await zip.exists()) await zip.delete(); } catch (_) {}
    }

    if (!mounted) return;
    Navigator.of(context).pop();

    if (res.success) {
      await ref.read(storiesNotifierProvider.notifier).load();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Importada: ${item.title}')));
      if (res.warnings.isNotEmpty) {
        await showWarningsDialog(context, warnings: res.warnings);
      }
    } else {
      final msg = res.warnings.isNotEmpty ? res.warnings.first : 'No se pudo importar la historia';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  List<PublishedStory> get _filteredItems {
    return _items.where((item) {
      final byGenre = _selectedGenre == 'Todos' || (item.genre.toLowerCase() == _selectedGenre.toLowerCase());
      final bySub = _selectedSubGenre == 'Todos' || (item.subGenre.toLowerCase() == _selectedSubGenre.toLowerCase());
      final byTags = _selectedTags.isEmpty || _selectedTags.every((t) => item.tags.map((e) => e.toLowerCase()).toSet().contains(t.toLowerCase()));
      return byGenre && bySub && byTags;
    }).toList();
  }

  Widget _buildFilters(BuildContext context) {
    // Construir listas de opciones a partir de los datos
    final genres = <String>{'Todos'}..addAll(_items.map((e) => e.genre).where((s) => s.trim().isNotEmpty));
    final subGenres = <String>{'Todos'}
      ..addAll(_items.where((e) => _selectedGenre == 'Todos' || e.genre.toLowerCase() == _selectedGenre.toLowerCase()).map((e) => e.subGenre).where((s) => s.trim().isNotEmpty));

    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            DropdownButton<String>(
              value: _selectedGenre,
              items: genres.map((g) => DropdownMenuItem(value: g, child: Text(g.isEmpty ? '—' : g))).toList(),
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _selectedGenre = v;
                  _selectedSubGenre = 'Todos';
                });
              },
            ),
            DropdownButton<String>(
              value: _selectedSubGenre,
              items: subGenres.map((g) => DropdownMenuItem(value: g, child: Text(g.isEmpty ? '—' : g))).toList(),
              onChanged: (v) {
                if (v == null) return;
                setState(() => _selectedSubGenre = v);
              },
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final tag = await showDialog<String>(
                  context: context,
                  builder: (ctx) {
                    final ctrl = TextEditingController();
                    return AlertDialog(
                      title: const Text('Agregar tag'),
                      content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: 'Escribe un tag')),
                      actions: [
                        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
                        ElevatedButton(onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()), child: const Text('Agregar')),
                      ],
                    );
                  },
                );
                if (tag != null && tag.isNotEmpty && _selectedTags.length < 5) {
                  setState(() => _selectedTags.add(tag));
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('Agregar tag'),
            ),
            Text('${_selectedTags.length}/5'),
            if (_selectedTags.isNotEmpty)
              Wrap(spacing: 6, children: _selectedTags.map((t) => Chip(label: Text(t), onDeleted: () => setState(() => _selectedTags.remove(t)))).toList()),
            if (_selectedGenre != 'Todos' || _selectedSubGenre != 'Todos' || _selectedTags.isNotEmpty)
              TextButton.icon(onPressed: () => setState(() { _selectedGenre = 'Todos'; _selectedSubGenre = 'Todos'; _selectedTags.clear(); }), icon: const Icon(Icons.clear), label: const Text('Limpiar filtros')),
          ]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text('Explorar', style: GoogleFonts.inter())),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : (_error != null)
                ? ListView(
                    children: [
                      const SizedBox(height: 48),
                      Center(child: Text('Error: $_error')),
                      const SizedBox(height: 12),
                      Center(
                        child: OutlinedButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Reintentar'),
                        ),
                      )
                    ],
                  )
                : (_items.isEmpty)
                    ? ListView(
                        children: const [
                          SizedBox(height: 48),
                          Center(child: Text('Aún no hay historias publicadas')),
                        ],
                      )
                    : ListView(
                        children: [
                          _buildFilters(context),
                          const Divider(height: 1),
                          ...List<Widget>.generate(_filteredItems.length, (index) {
                            final item = _filteredItems[index];
                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(12.0),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (item.coverUrl != null)
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(8),
                                          child: CachedNetworkImage(
                                            imageUrl: item.coverUrl!,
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
                                        )
                                      else
                                        Container(
                                          width: 88,
                                          height: 88,
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.surfaceContainerHighest,
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: const Icon(Icons.menu_book_outlined),
                                        ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(item.title, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                                            const SizedBox(height: 4),
                                            if (item.synopsis.isNotEmpty)
                                              Text(item.synopsis, maxLines: 3, overflow: TextOverflow.ellipsis),
                                            const SizedBox(height: 6),
                                            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                                              if (item.genre.isNotEmpty) Chip(label: Text(item.genre)),
                                              if (item.subGenre.isNotEmpty) Chip(label: Text(item.subGenre)),
                                              ...item.tags.take(5).map((t) => Chip(label: Text(t))).toList(),
                                            ]),
                                            const SizedBox(height: 8),
                                            Align(
                                              alignment: Alignment.centerRight,
                                              child: ElevatedButton.icon(
                                                onPressed: () => _importFromUrl(item),
                                                icon: const Icon(Icons.file_download),
                                                label: const Text('Importar'),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          })
                        ],
                      ),
      ),
    );
  }
}
