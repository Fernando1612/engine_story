// filepath: lib/providers/cloud_uploader_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/cloud_uploader.dart';

final cloudUploaderProvider = Provider<CloudUploader>((ref) {
  return StubCloudUploader();
});

