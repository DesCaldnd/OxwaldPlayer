import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/cover_image_cache.dart';
import '../theme/app_theme.dart';
import 'cover_art.dart';

/// Artwork of a track: the gradient placeholder while the picture is being found, then the real cover fading in.
///
/// [coverRef] / [audioPath] are `Track.coverRef` / `Track.path`; the picture comes from [coverImageCacheProvider]
/// (thumbnail for small sizes, a bigger one for grids and the player) and is decoded at the displayed size only.
class TrackCover extends ConsumerStatefulWidget {
  const TrackCover({
    super.key,
    required this.coverRef,
    required this.audioPath,
    this.size = AppSizes.cover,
    this.radius = AppRadii.r8,
    this.seed,
    this.colors,
    this.resolution,
  });

  final String? coverRef;
  final String audioPath;
  final double size;
  final double radius;
  final String? seed;
  final List<Color>? colors;

  /// Extraction size; by default chosen from [size].
  final CoverSize? resolution;

  @override
  ConsumerState<TrackCover> createState() => _TrackCoverState();
}

class _TrackCoverState extends ConsumerState<TrackCover> {
  CoverLease? _lease;
  String? _path;
  ImageProvider? _image;
  int _imagePx = 0;
  String? _imagePath;

  CoverSize get _resolution => widget.resolution ?? CoverSize.forDp(widget.size);

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(TrackCover old) {
    super.didUpdateWidget(old);
    if (old.coverRef != widget.coverRef || old.audioPath != widget.audioPath || old.resolution != widget.resolution) {
      _resolve();
    }
  }

  void _resolve() {
    _lease?.cancel();
    _lease = null;
    final cache = ref.read(coverImageCacheProvider);
    final hit = cache.peek(widget.coverRef, widget.audioPath, _resolution);
    if (hit.known) {
      _path = hit.path;
      return;
    }
    _path = null;
    _lease = cache.request(widget.audioPath, _resolution, (path) {
      _lease = null;
      if (mounted && path != null) setState(() => _path = path);
    });
  }

  @override
  void dispose() {
    _lease?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = _path;
    ImageProvider? image;
    if (path != null) {
      final px = (widget.size * MediaQuery.devicePixelRatioOf(context)).ceil();
      if (_image == null || _imagePx != px || _imagePath != path) {
        _imagePx = px;
        _imagePath = path;
        _image = ResizeImage(FileImage(File(path)), width: px, allowUpscaling: false);
      }
      image = _image;
    }
    return CoverArt(
      size: widget.size,
      radius: widget.radius,
      seed: widget.seed,
      colors: widget.colors,
      image: image,
      fadeIn: true,
    );
  }
}
