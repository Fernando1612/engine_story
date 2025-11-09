// filepath: lib/services/sheet_service.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/sheets_config.dart';

class SheetService {
  const SheetService();

  static const Duration _defaultTimeout = Duration(seconds: 20);
  static const int _maxRedirects = 5;

  // Convierte dinámicos a String de forma segura
  String _asString(dynamic v) => v == null ? '' : v.toString();

  // Valida que la URL sea http/https y tenga host, opcionalmente que apunte a un zip o enlace directo conocido
  bool isValidDownloadUrl(String url) {
    try {
      final uri = Uri.parse(url.trim());
      if (!(uri.isScheme('https') || uri.isScheme('http'))) return false;
      if ((uri.host).isEmpty) return false;
      // Aceptar enlaces Drive/Dropbox/OneDrive aunque no terminen en .zip
      final lower = url.toLowerCase();
      final looksZip = lower.endsWith('.zip');
      final looksDrive = lower.contains('drive.google.com') || lower.contains('docs.google.com');
      final looksDropbox = lower.contains('dropbox.com');
      final looksOneDrive = lower.contains('1drv.ms') || lower.contains('sharepoint.com');
      return looksZip || looksDrive || looksDropbox || looksOneDrive;
    } catch (_) {
      return false;
    }
  }

  // Detecta si la URL es de Google Drive (formas comunes)
  bool isGoogleDriveUrl(String url) {
    final low = url.toLowerCase();
    return low.contains('drive.google.com') || low.contains('docs.google.com');
  }

  // Normaliza enlaces conocidos a enlaces de descarga directa cuando es posible.
  // En particular, convierte:
  // - https://drive.google.com/file/d/FILEID/view?...
  // - https://drive.google.com/open?id=FILEID
  // a: https://drive.google.com/uc?export=download&id=FILEID
  // Si no puede normalizar, devuelve la misma URL trimada.
  String normalizeDownloadUrl(String url) {
    final s = url.trim();
    try {
      final uri = Uri.parse(s);
      final host = uri.host.toLowerCase();
      if (host.contains('drive.google.com')) {
        // Intentar extraer /file/d/ID
        final path = uri.path;
        final reg = RegExp(r"/file/d/([a-zA-Z0-9_-]+)");
        final m = reg.firstMatch(path);
        if (m != null && m.groupCount >= 1) {
          final id = m.group(1)!;
          return 'https://drive.google.com/uc?export=download&id=$id';
        }
        // Revisar query id
        final qid = uri.queryParameters['id'];
        if (qid != null && qid.isNotEmpty) {
          return 'https://drive.google.com/uc?export=download&id=$qid';
        }
        // Otro patrón: /uc?id= or /open
        final reg2 = RegExp(r'id=([a-zA-Z0-9_-]+)');
        final m2 = reg2.firstMatch(uri.query);
        if (m2 != null && m2.groupCount >= 1) {
          return 'https://drive.google.com/uc?export=download&id=${m2.group(1)!}';
        }
      }
      // Dropbox: forzar dl=1
      if (host.contains('dropbox.com')) {
        if (uri.queryParameters.containsKey('dl')) {
          return s;
        }
        final sep = s.contains('?') ? '&' : '?';
        return '$s${sep}dl=1';
      }
    } catch (_) {}
    return s;
  }

  // HEAD opcional para validar accesibilidad y tamaño (cuando el host lo soporta)
  Future<(bool ok, String? message)> headValidateUrl(String url, {int maxBytes = 200 * 1024 * 1024}) async {
    try {
      final normalized = normalizeDownloadUrl(url);
      final uri = Uri.parse(normalized);
      final resp = await http.head(uri).timeout(_defaultTimeout);
      if (resp.statusCode >= 400) {
        return (false, 'URL no accesible (HTTP ${resp.statusCode})');
      }
      final lenStr = resp.headers['content-length'];
      if (lenStr != null) {
        final len = int.tryParse(lenStr);
        if (len != null && len > maxBytes) {
          return (false, 'El archivo supera el límite (${(maxBytes / (1024 * 1024)).round()} MB)');
        }
      }
      final ctype = (resp.headers['content-type'] ?? '').toLowerCase();
      // Algunos hosts devuelven application/octet-stream, lo aceptamos
      if (ctype.isNotEmpty && ctype.contains('text/html')) {
        // Para Google Drive puede ocurrir una respuesta HTML intermedia; en ese caso devolvemos true con warning
        if (isGoogleDriveUrl(url)) {
          return (true, 'Advertencia: Google Drive puede devolver una página intermedia; la descarga podría requerir confirmación');
        }
        return (false, 'El enlace no parece un archivo descargable');
      }
      return (true, null);
    } on SocketException {
      return (false, 'Sin conexión a internet');
    } on HttpException catch (e) {
      return (false, 'Error HTTP: ${e.message}');
    } on FormatException {
      return (false, 'URL inválida');
    } on TimeoutException {
      return (false, 'Timeout de validación');
    } catch (e) {
      return (false, 'Error: $e');
    }
  }

  // Helper que hace POST y maneja redirecciones manualmente.
  // Para 307/308 repite POST en la Location; para 301/302/303 realiza GET en la Location.
  Future<http.Response> _postWithRedirects(Uri uri, Map<String, String> body) async {
    final client = http.Client();
    try {
      Uri current = uri;
      int redirects = 0;
      while (true) {
        final req = http.Request('POST', current);
        req.bodyFields = body;
        req.followRedirects = false; // manejamos manualmente
        final streamed = await client.send(req).timeout(_defaultTimeout);
        final status = streamed.statusCode;

        // Si 2xx, devolver la respuesta completa
        if (status >= 200 && status < 300) {
          return await http.Response.fromStream(streamed);
        }

        // Si es redirección y todavía podemos seguir
        if ((status == 301 || status == 302 || status == 303 || status == 307 || status == 308) && redirects < _maxRedirects) {
          redirects++;
          final location = streamed.headers['location'];
          // Cerrar el stream antes de continuar
          await streamed.stream.drain();
          if (location == null) {
            throw Exception('Redirección sin cabecera Location');
          }
          current = current.resolve(location);
          // 307/308 => repetir POST en la nueva location
          if (status == 307 || status == 308) {
            continue;
          }
          // 301/302/303 => realizar GET en la nueva location
          final getResp = await client.get(current).timeout(_defaultTimeout);
          return getResp;
        }

        // No es 2xx ni redirección procesable -> devolver la respuesta tal cual para que el caller la maneje
        return await http.Response.fromStream(streamed);
      }
    } finally {
      client.close();
    }
  }

  // -----------------------------------------------------------------
  // LECTURA (READ)
  // -----------------------------------------------------------------
  Future<Map<String, dynamic>> readData() async {
    try {
      final uri = Uri.parse(SCRIPT_URL);
      final response = await _postWithRedirects(uri, {
        'action': 'read',
        'sheetID': SHEET_ID,
      }).timeout(_defaultTimeout);

      if (response.statusCode == 200) {
        final result = json.decode(response.body) as Map<String, dynamic>;
        if (result['status'] == 'SUCCESS') {
          return result;
        } else {
          throw Exception(result['message'] ?? 'Fallo en la lectura (script error)');
        }
      } else {
        throw Exception('Fallo la conexión con el servidor: ${response.statusCode}');
      }
    } catch (e) {
      return {'status': 'FAILED', 'message': e.toString()};
    }
  }

  // -----------------------------------------------------------------
  // ESCRITURA (WRITE)
  // -----------------------------------------------------------------
  Future<Map<String, dynamic>> writeData(List<dynamic> rowData) async {
    try {
      final dataJsonString = json.encode(rowData);
      final uri = Uri.parse(SCRIPT_URL);
      final response = await _postWithRedirects(uri, {
        'action': 'write',
        'sheetID': SHEET_ID,
        'data': dataJsonString,
      }).timeout(_defaultTimeout);

      if (response.statusCode == 200) {
        final result = json.decode(response.body) as Map<String, dynamic>;
        if (result['status'] == 'SUCCESS') {
          return result;
        } else {
          throw Exception(result['message'] ?? 'Fallo en la escritura (script error)');
        }
      } else {
        throw Exception('Fallo la conexión con el servidor: ${response.statusCode}');
      }
    } catch (e) {
      return {'status': 'FAILED', 'message': e.toString()};
    }
  }

  // Helpers de columnas estándar
  Map<String, int> buildColumnIndex(List<dynamic> columns) {
    final idx = <String, int>{};
    for (int i = 0; i < columns.length; i++) {
      final key = (columns[i] as String?)?.trim();
      if (key != null && key.isNotEmpty) idx[key] = i;
    }
    return idx;
  }

  // Construye una fila base con columnas comunes; rellena faltantes con ''.
  List<dynamic> buildRow({
    required Map<String, int> idx,
    DateTime? createdAt,
    DateTime? updatedAt,
    required String storyId,
    required String title,
    String synopsis = '',
    required String downloadUrl,
    String? coverUrl,
    String? author,
    String? ownerId,
    int version = 1,
    String genre = '',
    String subGenre = '',
    List<String> tags = const [],
  }) {
    // Determinar longitud de fila a partir del máximo índice
    final length = (idx.values.isEmpty ? 0 : (idx.values.reduce((a, b) => a > b ? a : b) + 1));
    final row = List<dynamic>.filled(length, '', growable: true);
    void setIf(String key, dynamic value) {
      final i = idx[key];
      if (i != null) {
        if (row.length <= i) row.length = i + 1;
        row[i] = value ?? '';
      }
    }

    setIf('createdAt', (createdAt ?? DateTime.now().toUtc()).toIso8601String());
    setIf('updatedAt', (updatedAt ?? DateTime.now().toUtc()).toIso8601String());
    setIf('storyId', storyId);
    setIf('title', title);
    setIf('synopsis', synopsis);
    setIf('downloadUrl', normalizeDownloadUrl(downloadUrl));
    setIf('coverUrl', coverUrl);
    setIf('author', author);
    setIf('ownerId', ownerId);
    setIf('version', version.toString());
    setIf('genre', genre);
    setIf('subGenre', subGenre);
    // tags como CSV limitado a 5
    final sanitized = tags.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final unique = <String>{};
    final out = <String>[];
    for (final t in sanitized) {
      final k = t.toLowerCase();
      if (unique.add(k)) out.add(t);
      if (out.length >= 5) break;
    }
    setIf('tags', out.join(', '));
    return row;
  }

  Future<(Map<String, int> idx, List<List<dynamic>> rows)> _readAllIndexed() async {
    final res = await readData();
    if (res['status'] != 'SUCCESS') {
      throw Exception(res['message'] ?? 'No se pudo leer el catálogo');
    }
    final List<dynamic> columns = (res['columns'] as List<dynamic>? ?? []).toList();
    final idx = buildColumnIndex(columns);
    final List<dynamic> rowsDyn = (res['data'] as List<dynamic>? ?? []).toList();
    final rows = rowsDyn.whereType<List<dynamic>>().map((e) => e.toList()).toList();
    return (idx, rows);
  }

  // Busca la primera fila por storyId; devuelve tupla (rowIndex, rowValues)
  Future<(int rowIndex, List<dynamic> rowValues, Map<String, int> idx)?> findRowByStoryId(String storyId) async {
    final pair = await _readAllIndexed();
    final idx = pair.$1;
    final rows = pair.$2;
    final iStoryIdNullable = idx['storyId'];
    if (iStoryIdNullable == null) return null;
    final int iStoryId = iStoryIdNullable;
    for (int i = 0; i < rows.length; i++) {
      final row = rows[i];
      final sid = (iStoryId < row.length) ? _asString(row[iStoryId]) : '';
      if (sid == storyId) {
        return (i, row, idx);
      }
    }
    return null;
  }

  // Actualiza una fila por storyId. Si no existe, inserta una nueva.
  Future<Map<String, dynamic>> upsertRowByStoryId({
    required String storyId,
    required String title,
    required String synopsis,
    required String downloadUrl,
    String? coverUrl,
    String? author,
    String? ownerId,
    int? version,
    String genre = '',
    String subGenre = '',
    List<String> tags = const [],
  }) async {
    final existing = await findRowByStoryId(storyId);
    if (existing == null) {
      // Insertar nueva
      final readPair = await _readAllIndexed();
      final idx = readPair.$1;
      final row = buildRow(
        idx: idx,
        storyId: storyId,
        title: title,
        synopsis: synopsis,
        downloadUrl: downloadUrl,
        coverUrl: coverUrl,
        author: author,
        ownerId: ownerId,
        version: version ?? 1,
        genre: genre,
        subGenre: subGenre,
        tags: tags,
      );
      return await writeData(row);
    } else {
      final (rowIndex, rowValues, idx) = existing;
      // Construir nueva fila combinando valores existentes y nuevos, incrementando versión si no se pasa
      final iVersion = idx['version'];
      int newVersion = version ?? 1;
      if (iVersion != null && iVersion < rowValues.length) {
        final prevStr = _asString(rowValues[iVersion]);
        final prev = int.tryParse(prevStr) ?? 0;
        newVersion = version ?? (prev + 1);
      }
      final iTitle = idx['title'];
      final iSynopsis = idx['synopsis'];
      final iDownloadUrl = idx['downloadUrl'];
      final iCoverUrl = idx['coverUrl'];
      final iAuthor = idx['author'];
      final iOwnerId = idx['ownerId'];
      final iCreatedAt = idx['createdAt'];
      final iGenre = idx['genre'];
      final iSub = idx['subGenre'];
      final iTags = idx['tags'];

      // Mantener createdAt original
      DateTime? createdAt;
      if (iCreatedAt != null && iCreatedAt < rowValues.length) {
        final createdStr = _asString(rowValues[iCreatedAt]);
        createdAt = DateTime.tryParse(createdStr);
      }

      // Merge conserver
      String mergedGenre = genre;
      if ((mergedGenre.isEmpty) && iGenre != null && iGenre < rowValues.length) mergedGenre = _asString(rowValues[iGenre]);
      String mergedSub = subGenre;
      if ((mergedSub.isEmpty) && iSub != null && iSub < rowValues.length) mergedSub = _asString(rowValues[iSub]);
      List<String> mergedTags = tags;
      if (mergedTags.isEmpty && iTags != null && iTags < rowValues.length) {
        final rawTags = _asString(rowValues[iTags]);
        mergedTags = rawTags.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      }

      final merged = buildRow(
        idx: idx,
        createdAt: createdAt,
        updatedAt: DateTime.now().toUtc(),
        storyId: storyId,
        title: title.isNotEmpty || iTitle == null || iTitle >= rowValues.length ? title : _asString(rowValues[iTitle]),
        synopsis: synopsis.isNotEmpty || iSynopsis == null || iSynopsis >= rowValues.length ? synopsis : _asString(rowValues[iSynopsis]),
        downloadUrl: downloadUrl.isNotEmpty || iDownloadUrl == null || iDownloadUrl >= rowValues.length ? downloadUrl : _asString(rowValues[iDownloadUrl]),
        coverUrl: coverUrl ?? (iCoverUrl != null && iCoverUrl < rowValues.length ? _asString(rowValues[iCoverUrl]) : null),
        author: author ?? (iAuthor != null && iAuthor < rowValues.length ? _asString(rowValues[iAuthor]) : null),
        ownerId: ownerId ?? (iOwnerId != null && iOwnerId < rowValues.length ? _asString(rowValues[iOwnerId]) : null),
        version: newVersion,
        genre: mergedGenre,
        subGenre: mergedSub,
        tags: mergedTags,
      );
      return await writeData(merged);
    }
  }

  // Elimina por storyId si el Apps Script lo soporta (action=delete). Si no, devuelve FAILED.
  Future<Map<String, dynamic>> deleteRowByStoryId(String storyId, {String? ownerId}) async {
    try {
      final uri = Uri.parse(SCRIPT_URL);
      final body = <String, String>{
        'action': 'delete',
        'sheetID': SHEET_ID,
        'storyId': storyId,
      };
      if (ownerId != null && ownerId.isNotEmpty) body['ownerId'] = ownerId;
      final resp = await _postWithRedirects(uri, body).timeout(_defaultTimeout);
      if (resp.statusCode == 200) {
        final result = json.decode(resp.body) as Map<String, dynamic>;
        if (result['status'] == 'SUCCESS') return result;
        throw Exception(result['message'] ?? 'Fallo al borrar (script)');
      }
      throw Exception('HTTP ${resp.statusCode}');
    } catch (e) {
      return {'status': 'FAILED', 'message': e.toString()};
    }
  }
}
