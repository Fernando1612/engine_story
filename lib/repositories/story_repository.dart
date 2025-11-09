// filepath: lib/repositories/story_repository.dart
import 'dart:io';

abstract class StoryRepository {
  /// Crea una historia: genera un id, crea stories/<id>/{assets,db}/ y manifest.json
  /// Devuelve el id creado.
  Future<String> createStory(String title);

  /// Crea/actualiza la estructura de carpetas y el manifest (título y updatedAt).
  Future<void> ensureScaffold({required String id, required String title});

  /// Lee el manifest como mapa (puede ser null si no existe)
  Future<Map<String, dynamic>?> readManifest(String id);

  /// Establece el ownerId (propietario) en el manifest de la historia.
  Future<void> setOwner(String id, String ownerId);

  /// Actualiza la sinopsis en el manifest.
  Future<void> updateSynopsis(String id, String synopsis);

  /// Actualiza metadatos: género, subgénero y tags en el manifest.
  Future<void> updateMetadata(String id, {String? genre, String? subGenre, List<String>? tags});

  /// Copia la portada a la carpeta de la historia y actualiza el manifest.
  /// Devuelve la ruta absoluta de la portada guardada.
  Future<String> updateCover(String id, String sourceFilePath);

  /// Escribe el snapshot de BD de la historia en stories/<id>/db/export.json
  Future<File> writeDbSnapshot(String id, String jsonString);

  /// Comprime la carpeta de la historia en exports/<fileName>.zip (o <id>.zip si no se provee)
  /// y devuelve el File resultante. fileName no debe incluir rutas.
  Future<File> exportAsZip(String id, {String? fileName});

  /// Elimina la carpeta de la historia (stories/<id>) y artefactos asociados (por ejemplo, exports/<id>.zip
  /// y, si existe, exports/<titulo>.zip). Debe ser tolerante a errores y a que no existan archivos.
  Future<void> deleteStoryFiles(String id);

  /// Devuelve la ruta absoluta a la carpeta raíz de la historia
  Future<Directory> getStoryDir(String id);
}
