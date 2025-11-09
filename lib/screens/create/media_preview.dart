import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class MediaPreview extends StatelessWidget {
  final String? mediaPath;
  final String? mediaType; // 'image' | 'gif' | 'video'
  final VideoPlayerController? videoController;

  const MediaPreview({Key? key, required this.mediaPath, required this.mediaType, required this.videoController}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (mediaPath == null) return const SizedBox.shrink();

    if (mediaType == 'video' && videoController != null && videoController!.value.isInitialized) {
      return AspectRatio(
        aspectRatio: videoController!.value.aspectRatio,
        child: VideoPlayer(videoController!),
      );
    }

    return Image.file(File(mediaPath!), fit: BoxFit.contain);
  }
}

