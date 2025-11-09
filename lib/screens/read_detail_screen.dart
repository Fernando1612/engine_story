import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:video_player/video_player.dart';

import '../models/story_model.dart';
import '../models/page_model.dart';
import '../providers/stories_provider.dart';
import '../services/vibration_service.dart';
import '../services/flash_service.dart';
import '../services/audio_service.dart';
import '../services/tts_service.dart';
import '../services/story_engine.dart';
import '../models/reading_mode.dart';
// import 'qr_scanner_screen.dart';

class ReadDetailScreen extends ConsumerStatefulWidget {
  final String storyId;
  const ReadDetailScreen({Key? key, required this.storyId}) : super(key: key);

  @override
  ConsumerState<ReadDetailScreen> createState() => _ReadDetailScreenState();
}

class _ReadDetailScreenState extends ConsumerState<ReadDetailScreen> {
  int _currentPage = 0;
  VideoPlayerController? _videoController;
  PageController? _pageController;
  Timer? _saveProgressTimer;
  int? _lastEnteredIndex; // para evitar re-ejecutar on_enter repetidamente
  bool _initialIndexLoaded = false; // nuevo: evitar mostrar página 0 antes de cargar progreso

  final VibrationService _vibration = VibrationService();
  final FlashService _flash = FlashService();
  final AudioService _audio = AudioService();
  final TtsService _tts = TtsService();
  late final StoryEngine _engine;

  Story? _story;

  // Estado del modo de lectura
  ReadingMode _readingMode = ReadingMode.ltr;

  // Estado de efectos de UI (fade)
  double _mediaOpacity = 1.0;
  double _textOpacity = 1.0;
  double _overlayOpacity = 0.0;
  Duration _mediaFadeDuration = const Duration(milliseconds: 300);
  Duration _textFadeDuration = const Duration(milliseconds: 300);
  Duration _overlayFadeDuration = const Duration(milliseconds: 300);

  // Estado para ui_shake
  Offset _shakeOffset = Offset.zero;
  Timer? _shakeTimer;

  // Estado visual avanzado
  double _mediaScale = 1.0;
  Offset _mediaOffset = Offset.zero;
  double _mediaBlurSigma = 0.0;
  Color _overlayColor = Colors.black;

  // Typing effect
  String _typingFullText = '';
  int _typingVisible = -1; // -1 => no typing activo
  Timer? _typingTimer;

  // Estado de bloqueo de UI
  bool _uiLocked = false;

  // Zoom de página (InteractiveViewer)
  final TransformationController _pageZoomController = TransformationController();

  @override
  void initState() {
    super.initState();
    // Modo inmersivo para una experiencia full-screen
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    // Inicializar engine con callbacks
    _engine = StoryEngine(
      audio: _audio,
      tts: _tts,
      goToPage: (idx) {
        if (!mounted) return;
        if (_pageController != null) {
          try {
            _pageController!.jumpToPage(idx);
            setState(() => _currentPage = idx);
          } catch (_) {}
        }
      },
      vibrateCallback: (duration) => _vibration.vibrate(duration: duration),
      flashCallback: (duration) => _flash.flashFor(duration),
      uiEffectCallback: (action, params) async {
        if (!mounted) return;
        if (action == 'lock_ui') {
          setState(() => _uiLocked = true);
          return;
        }
        if (action == 'unlock_ui') {
          setState(() => _uiLocked = false);
          return;
        }
        if (action == 'media_zoom') {
          final toScale = (params['toScale'] is num) ? (params['toScale'] as num).toDouble() : (double.tryParse('${params['toScale']}') ?? 1.0);
          final ms = (params['duration'] is int) ? params['duration'] as int : (int.tryParse('${params['duration']}') ?? 800);
          final begin = _mediaScale;
          final end = toScale;
          final start = DateTime.now();
          final total = Duration(milliseconds: ms);
          Timer.periodic(const Duration(milliseconds: 16), (t) {
            final frac = (DateTime.now().difference(start).inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
            setState(() => _mediaScale = begin + (end - begin) * frac);
            if (frac >= 1.0) t.cancel();
          });
          return;
        }
        if (action == 'media_pan') {
          final dx = (params['dx'] is num) ? (params['dx'] as num).toDouble() : (double.tryParse('${params['dx']}') ?? 0.0);
          final dy = (params['dy'] is num) ? (params['dy'] as num).toDouble() : (double.tryParse('${params['dy']}') ?? 0.0);
          final ms = (params['duration'] is int) ? params['duration'] as int : (int.tryParse('${params['duration']}') ?? 800);
          final begin = _mediaOffset;
          final end = Offset(dx, dy);
          final start = DateTime.now();
          final total = Duration(milliseconds: ms);
          Timer.periodic(const Duration(milliseconds: 16), (t) {
            final frac = (DateTime.now().difference(start).inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
            setState(() => _mediaOffset = Offset(
              begin.dx + (end.dx - begin.dx) * frac,
              begin.dy + (end.dy - begin.dy) * frac,
            ));
            if (frac >= 1.0) t.cancel();
          });
          return;
        }
        if (action == 'media_blur') {
          final toSigma = (params['toSigma'] is num) ? (params['toSigma'] as num).toDouble() : (double.tryParse('${params['toSigma']}') ?? 0.0);
          final ms = (params['duration'] is int) ? params['duration'] as int : (int.tryParse('${params['duration']}') ?? 500);
          final begin = _mediaBlurSigma;
          final end = toSigma;
          final start = DateTime.now();
          final total = Duration(milliseconds: ms);
          Timer.periodic(const Duration(milliseconds: 16), (t) {
            final frac = (DateTime.now().difference(start).inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
            setState(() => _mediaBlurSigma = begin + (end - begin) * frac);
            if (frac >= 1.0) t.cancel();
          });
          return;
        }
        if (action == 'overlay_tint') {
          final colorStr = (params['color'] as String?) ?? '#000000';
          final to = (params['to'] is num) ? (params['to'] as num).toDouble().clamp(0.0, 1.0) : (double.tryParse('${params['to']}') ?? 0.5);
          final ms = (params['duration'] is int) ? params['duration'] as int : (int.tryParse('${params['duration']}') ?? 300);
          Color base = _overlayColor;
          Color target = _parseHexColor(colorStr);
          double begin = _overlayOpacity;
          double end = to;
          final start = DateTime.now();
          final total = Duration(milliseconds: ms);
          Timer.periodic(const Duration(milliseconds: 16), (t) {
            final frac = (DateTime.now().difference(start).inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
            setState(() {
              _overlayColor = Color.lerp(base, target, frac) ?? target;
              _overlayOpacity = begin + (end - begin) * frac;
            });
            if (frac >= 1.0) t.cancel();
          });
          return;
        }
        if (action == 'text_typing') {
          final cps = (params['cps'] is num) ? (params['cps'] as num).toDouble().clamp(1.0, 60.0) : (double.tryParse('${params['cps']}') ?? 18.0);
          final startFrom = (params['startFrom'] is num) ? (params['startFrom'] as num).toDouble().clamp(0.0, 1.0) : (double.tryParse('${params['startFrom']}') ?? 0.0);
          final s = _story;
          if (s == null || s.pages.isEmpty) return;
          final text = s.pages[_currentPage].text;
          if (text.isEmpty) return;
          _typingTimer?.cancel();
          setState(() {
            _typingFullText = text;
            _typingVisible = (text.length * startFrom).floor().clamp(0, text.length);
          });
          final perCharMs = (1000 / cps).round();
          _typingTimer = Timer.periodic(Duration(milliseconds: perCharMs), (t) {
            if (!mounted) {
              t.cancel();
              return;
            }
            setState(() {
              _typingVisible = (_typingVisible + 1).clamp(0, _typingFullText.length);
            });
            if (_typingVisible >= _typingFullText.length) t.cancel();
          });
          return;
        }
        if (action == 'ui_shake') {
          final duration = (params['duration'] is int) ? params['duration'] as int : (int.tryParse('${params['duration']}') ?? 300);
          final intensity = (params['intensity'] is num) ? (params['intensity'] as num).toDouble().clamp(0.0, 1.0) : 0.5;
          _shakeTimer?.cancel();
          final start = DateTime.now();
          const tick = Duration(milliseconds: 16);
          _shakeTimer = Timer.periodic(tick, (t) {
            final elapsed = DateTime.now().difference(start).inMilliseconds;
            final frac = (elapsed / duration).clamp(0.0, 1.0);
            final damp = (1.0 - frac);
            final dx = (math.sin(elapsed * 0.05) * 8.0 * intensity * damp);
            final dy = (math.cos(elapsed * 0.07) * 8.0 * intensity * damp);
            setState(() => _shakeOffset = Offset(dx, dy));
            if (elapsed >= duration) {
              t.cancel();
              setState(() => _shakeOffset = Offset.zero);
            }
          });
          return;
        }
        if (action == 'go_to_page_animated') {
          final mode = (params['mode'] as String?) ?? 'absolute';
          final duration = (params['duration'] is int) ? params['duration'] as int : (int.tryParse('${params['duration']}') ?? 300);
          final curveStr = (params['curve'] as String?) ?? 'easeOut';
          final curve = _curveFromString(curveStr);
          int targetIdx = _currentPage;
          if (mode == 'absolute') {
            targetIdx = (params['index'] as int?) ?? 0;
          } else {
            final rel = (params['relative'] as int?) ?? 1;
            targetIdx = (_currentPage + rel);
          }
          final s = _story;
          if (_pageController != null && s != null && s.pages.isNotEmpty) {
            targetIdx = targetIdx.clamp(0, s.pages.length - 1);
            try {
              await _pageController!.animateToPage(targetIdx, duration: Duration(milliseconds: duration), curve: curve);
              setState(() => _currentPage = targetIdx);
            } catch (_) {}
          }
          return;
        }
        // Fades
        final target = (params['target'] as String? ?? 'media').toLowerCase();
        final int ms = params['duration'] is int
            ? params['duration'] as int
            : (params['duration'] is String ? int.tryParse(params['duration']) ?? 300 : 300);
        double? to;
        final rawTo = params['to'];
        if (rawTo is num) to = rawTo.toDouble();
        if (rawTo is String) to = double.tryParse(rawTo);
        to ??= (action == 'ui_fade_in' ? 1.0 : 0.0);
        to = to.clamp(0.0, 1.0);

        setState(() {
          switch (target) {
            case 'text':
              _textFadeDuration = Duration(milliseconds: ms.clamp(0, 10000));
              _textOpacity = to!;
              break;
            case 'overlay':
              _overlayFadeDuration = Duration(milliseconds: ms.clamp(0, 10000));
              _overlayOpacity = to!;
              break;
            case 'media':
            default:
              _mediaFadeDuration = Duration(milliseconds: ms.clamp(0, 10000));
              _mediaOpacity = to!;
              break;
          }
        });
      },
    );

    // Cargar la última página leída de esta historia
    _loadInitialPageIndex();
  }

  Future<void> _loadInitialPageIndex() async {
    try {
      final last = await ref.read(storiesNotifierProvider.notifier).getLastPageIndex(widget.storyId);
      if (!mounted) return;
      setState(() {
        _currentPage = last;
        _pageController = PageController(initialPage: _currentPage);
        _initialIndexLoaded = true;
      });
    } catch (_) {
      // fallback seguro
      setState(() {
        _pageController = PageController(initialPage: _currentPage);
        _initialIndexLoaded = true;
      });
    }
  }

  @override
  void dispose() {
    // Restaurar barras del sistema cuando salimos
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    // Guardar progreso actual inmediatamente (por si el debounce no disparó)
    try {
      ref.read(storiesNotifierProvider.notifier).setLastPageIndex(widget.storyId, _currentPage);
    } catch (_) {}
    _videoController?.dispose();
    _pageController?.dispose();
    _saveProgressTimer?.cancel();
    _typingTimer?.cancel();
    _shakeTimer?.cancel();
    _audio.dispose();
    _tts.dispose();
    _pageZoomController.dispose();
    super.dispose();
  }

  Future<void> _initVideoFor(PageModel page) async {
    if (page.mediaType != 'video' || page.mediaPath == null) return;
    try {
      _videoController?.dispose();
      _videoController = VideoPlayerController.file(File(page.mediaPath!));
      await _videoController!.initialize();
      _videoController!.setLooping(true);
      setState(() {});
      _videoController!.play();
    } catch (_) {
      _videoController = null;
    }
  }

  // Convierte strings hex (#RRGGBB o #AARRGGBB) a Color
  Color _parseHexColor(String input) {
    String s = input.trim();
    if (s.startsWith('#')) s = s.substring(1);
    if (s.length == 6) {
      s = 'FF$s';
    }
    int? value = int.tryParse(s, radix: 16);
    if (value == null) return Colors.black;
    return Color(value);
  }

  // Mapea nombres comunes de curvas a Curves
  Curve _curveFromString(String name) {
    switch (name.trim().toLowerCase()) {
      case 'linear':
        return Curves.linear;
      case 'easein':
      case 'ease_in':
        return Curves.easeIn;
      case 'easeout':
      case 'ease_out':
        return Curves.easeOut;
      case 'easeinout':
      case 'ease_in_out':
        return Curves.easeInOut;
      case 'decelerate':
        return Curves.decelerate;
      case 'fastoutslowin':
      case 'fast_out_slow_in':
        return Curves.fastOutSlowIn;
      case 'bouncein':
      case 'bounce_in':
        return Curves.bounceIn;
      case 'bounceout':
      case 'bounce_out':
        return Curves.bounceOut;
      case 'elasticin':
      case 'elastic_in':
        return Curves.elasticIn;
      case 'elasticout':
      case 'elastic_out':
        return Curves.elasticOut;
      default:
        return Curves.easeOut;
    }
  }

  String _readingModeLabel() {
    switch (_readingMode) {
      case ReadingMode.ltr:
        return 'L→R';
      case ReadingMode.rtl:
        return 'R→L';
      case ReadingMode.webtoon:
        return 'Webtoon';
    }
  }

  // Helper para invocar on_enter cuando cambiamos a una página
  void _maybeApplyEnterForIndex(int index, List<PageModel> pages) {
    if (!mounted) return;
    if (_lastEnteredIndex == index) return;
    if (index < 0 || index >= pages.length) return;
    _lastEnteredIndex = index;
    // run in microtask so UI isn't blocked
    Future.microtask(() => _engine.handleTrigger(trigger: 'on_enter', page: pages[index]));
  }

  PopupMenuButton<ReadingMode> _buildReadingModeMenu() {
    return PopupMenuButton<ReadingMode>(
      tooltip: 'Modo de lectura',
      icon: const Icon(Icons.menu_book_outlined, color: Colors.white),
      onSelected: (mode) {
        setState(() {
          // Si pasamos a manga (RTL) y estamos al inicio, saltar al final por conveniencia
          if (mode == ReadingMode.rtl && _readingMode != ReadingMode.rtl && _story != null && _story!.pages.isNotEmpty && _currentPage == 0) {
            _currentPage = _story!.pages.length - 1;
          }
          _readingMode = mode;
        });
        // Intentar sincronizar el PageController con el nuevo índice/mode
        if (_pageController != null) {
          try {
            _pageController!.jumpToPage(_currentPage);
          } catch (_) {
            // ignore: no-op
          }
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: ReadingMode.ltr,
          child: Row(children: const [Icon(Icons.arrow_forward, size: 18), SizedBox(width: 8), Text('Tradicional L→R')]),
        ),
        PopupMenuItem(
          value: ReadingMode.rtl,
          child: Row(children: const [Icon(Icons.arrow_back, size: 18), SizedBox(width: 8), Text('Manga R→L')]),
        ),
        PopupMenuItem(
          value: ReadingMode.webtoon,
          child: Row(children: const [Icon(Icons.swap_vert, size: 18), SizedBox(width: 8), Text('Webtoon (vertical)')]),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final storiesAsync = ref.watch(storiesNotifierProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Watermark de fondo con el ícono menu_book_outlined, muy sutil
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: Opacity(
                  opacity: 0.035,
                  child: Icon(Icons.menu_book_outlined, size: MediaQuery.of(context).size.shortestSide * 1.2, color: Colors.white),
                ),
              ),
            ),
          ),

          // Contenido
          Positioned.fill(
            child: storiesAsync.when(
              data: (list) {
                _story = list.firstWhere((s) => s.id == widget.storyId, orElse: () => Story(title: ''));
                if (_story == null || _story!.pages.isEmpty) {
                  return Center(child: Text('Historia no encontrada o sin páginas', style: GoogleFonts.inter(color: Colors.white)));
                }
                final pages = _story!.pages;

                // Esperar a que cargue el índice inicial para evitar saltos a página 0
                if (!_initialIndexLoaded) {
                  return const Center(child: CircularProgressIndicator(color: Colors.white));
                }

                // Asegurar que el índice inicial esté dentro del rango y sincronizar el controlador
                final desiredIndex = _currentPage.clamp(0, pages.length - 1);
                if (_pageController == null) {
                  _pageController = PageController(initialPage: desiredIndex);
                  _currentPage = desiredIndex;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    _maybeApplyEnterForIndex(_currentPage, pages);
                  });
                } else if (desiredIndex != _currentPage) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    _pageController!.jumpToPage(desiredIndex);
                    setState(() => _currentPage = desiredIndex);
                    _maybeApplyEnterForIndex(desiredIndex, pages);
                  });
                }

                final currentPage = pages[_currentPage];
                // init video if needed
                if (_videoController == null && currentPage.mediaType == 'video') {
                  _initVideoFor(currentPage);
                }

                final isWebtoon = _readingMode == ReadingMode.webtoon;
                final isRTL = _readingMode == ReadingMode.rtl;

                return PageView.builder(
                  controller: _pageController,
                  itemCount: pages.length,
                  scrollDirection: isWebtoon ? Axis.vertical : Axis.horizontal,
                  reverse: isRTL,
                  physics: (_uiLocked || !_pageZoomController.value.isIdentity()) ? const NeverScrollableScrollPhysics() : null,
                  onPageChanged: (index) async {
                    setState(() {
                      _currentPage = index;
                    });

                    // Resetear zoom al cambiar de página
                    try { _pageZoomController.value = Matrix4.identity(); } catch (_) {}

                    // Debouncear y persistir progreso de lectura en background
                    _saveProgressTimer?.cancel();
                    _saveProgressTimer = Timer(const Duration(milliseconds: 500), () {
                      ref.read(storiesNotifierProvider.notifier).setLastPageIndex(widget.storyId, index);
                    });

                    // Ejecutar interacciones de tipo on_enter para la nueva página
                    _maybeApplyEnterForIndex(index, pages);

                    final p = pages[index];
                    // initialize video for new page
                    if (p.mediaType == 'video') {
                      await _initVideoFor(p);
                    } else {
                      _videoController?.pause();
                      _videoController?.dispose();
                      _videoController = null;
                    }
                  },
                  itemBuilder: (context, index) {
                    final PageModel p = pages[index];
                    Widget media;
                    if (p.mediaType == 'video' && _videoController != null && _videoController!.value.isInitialized) {
                      media = AspectRatio(aspectRatio: _videoController!.value.aspectRatio, child: VideoPlayer(_videoController!));
                    } else if (p.mediaPath != null) {
                      media = Image.file(File(p.mediaPath!), fit: BoxFit.contain);
                    } else {
                      media = Container(
                        color: Colors.black,
                        child: const Center(child: Icon(Icons.image_not_supported, color: Colors.white54, size: 64)),
                      );
                    }

                    // Aplicar transformaciones y efectos a la media
                    Widget mediaWithFx = Transform.translate(
                      offset: _mediaOffset,
                      child: Transform.scale(
                        scale: _mediaScale,
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(sigmaX: _mediaBlurSigma, sigmaY: _mediaBlurSigma),
                          child: media,
                        ),
                      ),
                    );

                    mediaWithFx = AnimatedOpacity(
                      duration: _mediaFadeDuration,
                      opacity: _mediaOpacity,
                      child: mediaWithFx,
                    );

                    // Texto con efecto de tipeo (si activo)
                    String textToShow;
                    if (_typingVisible >= 0 && _typingVisible <= _typingFullText.length) {
                      textToShow = _typingFullText.substring(0, _typingVisible);
                    } else {
                      textToShow = p.text;
                    }

                    final textWidget = AnimatedOpacity(
                      duration: _textFadeDuration,
                      opacity: _textOpacity,
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Text(
                          textToShow,
                          style: GoogleFonts.inter(color: Colors.white, fontSize: 18.0, height: 1.4),
                          textAlign: TextAlign.left,
                        ),
                      ),
                    );

                    // Overlay de color
                    final overlayWidget = AnimatedOpacity(
                      duration: _overlayFadeDuration,
                      opacity: _overlayOpacity,
                      child: Container(color: _overlayColor),
                    );

                    return InteractiveViewer(
                      transformationController: _pageZoomController,
                      minScale: 1.0,
                      maxScale: 4.0,
                      panEnabled: true,
                      scaleEnabled: true,
                      boundaryMargin: const EdgeInsets.all(80),
                      onInteractionUpdate: (_) {
                        // Forzar rebuild para actualizar physics según zoom
                        if (mounted) setState(() {});
                      },
                      child: Transform.translate(
                        offset: _shakeOffset,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // Media centrada
                            Center(child: mediaWithFx),
                            // Overlay
                            Positioned.fill(child: overlayWidget),
                            // Texto en la parte inferior
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: SafeArea(
                                minimum: const EdgeInsets.only(bottom: 24),
                                child: textWidget,
                              ),
                            ),
                            // Botón de modo de lectura
                            Positioned(
                              top: 12,
                              right: 12,
                              child: _buildReadingModeMenu(),
                            ),
                            // Indicador de modo de lectura y progreso (página/total)
                            Positioned(
                              bottom: 16,
                              left: 16,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  '${_readingModeLabel()} • ${_currentPage + 1}/${pages.length}',
                                  style: GoogleFonts.inter(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                             // Botón para restaurar zoom (visible solo si hay zoom activo)
                             Positioned(
                               bottom: 16,
                               right: 16,
                               child: AnimatedOpacity(
                                 duration: const Duration(milliseconds: 200),
                                 opacity: _pageZoomController.value.isIdentity() ? 0.0 : 1.0,
                                 child: IgnorePointer(
                                   ignoring: _pageZoomController.value.isIdentity(),
                                   child: FloatingActionButton(
                                     heroTag: 'resetZoom_${index}',
                                     mini: true,
                                     backgroundColor: Colors.black54,
                                     tooltip: 'Restaurar zoom',
                                     onPressed: () {
                                       try {
                                         _pageZoomController.value = Matrix4.identity();
                                       } catch (_) {}
                                       if (mounted) setState(() {});
                                     },
                                     child: const Icon(Icons.center_focus_strong, color: Colors.white),
                                   ),
                                 ),
                               ),
                             ),
                           ],
                         ),
                       ),
                     );
                   },
                 );
               },
               loading: () => const Center(child: CircularProgressIndicator(color: Colors.white)),
               error: (e, st) => Center(
                 child: Padding(
                   padding: const EdgeInsets.all(16.0),
                   child: Text('Error al cargar historias\n$e', style: GoogleFonts.inter(color: Colors.white)),
                 ),
               ),
            ),
          ),
        ],
      ),
    );
  }
}

