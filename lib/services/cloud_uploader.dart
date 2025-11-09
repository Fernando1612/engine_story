// filepath: lib/services/cloud_uploader.dart
import 'dart:io';

/// Interfaz para subir archivos a la nube (Drive/OneDrive/etc.)
/// Debe retornar un link público de descarga.
abstract class CloudUploader {
  Future<String> upload(File file, {String? name});
}

/// Implementación stub: aún no sube, sólo lanza UnimplementedError.
class StubCloudUploader implements CloudUploader {
  @override
  Future<String> upload(File file, {String? name}) async {
    throw UnimplementedError('Cloud upload no implementado aún');
  }
}

