import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Shared disk cache for all network images (30-day retention, up to 500 images).
class OneRoomImageCache {
  static final CacheManager instance = CacheManager(
    Config(
      'oneroom_image_cache',
      stalePeriod: const Duration(days: 30),
      maxNrOfCacheObjects: 500,
    ),
  );
}

/// Returns a disk-cached [ImageProvider] for avatars / decorations.
ImageProvider cachedImageProvider(String url) {
  if (kIsWeb) return NetworkImage(url);
  return CachedNetworkImageProvider(
    url,
    cacheManager: OneRoomImageCache.instance,
  );
}

class SafeWebImage extends StatefulWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final Widget Function(BuildContext, Object, StackTrace?)? errorBuilder;
  final Widget Function(BuildContext, Widget, ImageChunkEvent?)? loadingBuilder;

  const SafeWebImage(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.fit,
    this.errorBuilder,
    this.loadingBuilder,
  });

  @override
  State<SafeWebImage> createState() => _SafeWebImageState();
}

class _SafeWebImageState extends State<SafeWebImage> {
  bool _hasError = false;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    // On web, checking URL existence via HEAD request is tricky due to CORS.
    // We will rely on Image.network's built-in error handling.
    _checked = true;
  }

  @override
  void didUpdateWidget(SafeWebImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      setState(() {
        _hasError = false;
        // _checked = false;
      });
    }
  }

  // Removed _checkUrl that used dart:io HttpClient

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      if (widget.errorBuilder != null) {
        return widget.errorBuilder!(context, Exception('404 Not Found'), null);
      }
      return const SizedBox.shrink();
    }

    if (!_checked) {
      // Show loading or transparent while checking
      if (widget.loadingBuilder != null) {
        return widget.loadingBuilder!(context, const SizedBox.shrink(), null);
      }
      return const SizedBox.shrink();
    }

    // Decode images at display size (2x for retina) to save RAM on low-end phones.
    final int? memCacheWidth =
        (widget.width != null && widget.width!.isFinite && widget.width! > 0)
        ? (widget.width! * 2).round()
        : null;
    final int? memCacheHeight =
        (widget.height != null &&
            widget.height!.isFinite &&
            widget.height! > 0)
        ? (widget.height! * 2).round()
        : null;

    if (kIsWeb) {
      return Image.network(
        widget.url,
        cacheWidth: memCacheWidth,
        cacheHeight: memCacheHeight,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        errorBuilder: widget.errorBuilder,
        loadingBuilder: widget.loadingBuilder,
      );
    }

    return CachedNetworkImage(
      imageUrl: widget.url,
      cacheManager: OneRoomImageCache.instance,
      memCacheWidth: memCacheWidth,
      memCacheHeight: memCacheHeight,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      errorWidget: widget.errorBuilder != null
          ? (context, url, error) =>
              widget.errorBuilder!(context, error, null)
          : null,
      placeholder: widget.loadingBuilder != null
          ? (context, url) => widget.loadingBuilder!(
                context,
                const SizedBox.shrink(),
                null,
              )
          : null,
    );
  }
}
