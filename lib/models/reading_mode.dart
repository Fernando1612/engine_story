// Definición simple del modo de lectura utilizada por ReadDetailScreen
enum ReadingMode {
  ltr,
  rtl,
  webtoon,
}

// Extensión opcional para obtener una etiqueta legible (en español) si se necesita
extension ReadingModeLabel on ReadingMode {
  String get label {
    switch (this) {
      case ReadingMode.ltr:
        return 'L→R';
      case ReadingMode.rtl:
        return 'R→L';
      case ReadingMode.webtoon:
        return 'Vertical';
    }
  }
}

