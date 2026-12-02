import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Etkinlik kapak görsellerini disk + RAM önbelleğiyle hızlı yükleyen ortak bileşen.
class EventCoverImage extends StatelessWidget {
  final String? imageUrl;
  final String category;
  final double? height;
  final double? width;
  final BoxFit fit;
  final int cacheWidth;
  final String? fallbackAssetPath;
  final double fallbackIconSize;

  const EventCoverImage({
    super.key,
    this.imageUrl,
    required this.category,
    this.height,
    this.width,
    this.fit = BoxFit.cover,
    this.cacheWidth = 600,
    this.fallbackAssetPath,
    this.fallbackIconSize = 36,
  });

  static const Color _primaryColor = Color(0xFF6A1221);

  static String defaultUrlForCategory(String category, {int width = 500}) {
    final cat = category.toLowerCase();
    String photoId = 'photo-1514525253161-7a46d19cd819';
    if (cat.contains('spor') || cat.contains('futbol')) {
      photoId = 'photo-1461896836934-ffe607ba8211';
    } else if (cat.contains('müzik') || cat.contains('konser')) {
      photoId = 'photo-1511671782779-c97d3d27a1d4';
    } else if (cat.contains('eğitim') || cat.contains('seminer')) {
      photoId = 'photo-1523240795612-9a054b0db644';
    } else if (cat.contains('oyun')) {
      photoId = 'photo-1511512578047-dfb367046420';
    } else if (cat.contains('yemek') || cat.contains('kahve')) {
      photoId = 'photo-1555396273-367ea4eb4db5';
    }
    return 'https://images.unsplash.com/$photoId?auto=format&fit=crop&w=$width&q=75';
  }

  static IconData iconForCategory(String category) {
    final cat = category.toLowerCase();
    if (cat.contains('spor') || cat.contains('futbol')) {
      return Icons.fitness_center_rounded;
    } else if (cat.contains('müzik') || cat.contains('konser')) {
      return Icons.music_note_rounded;
    } else if (cat.contains('eğitim') || cat.contains('seminer')) {
      return Icons.school_rounded;
    } else if (cat.contains('oyun')) {
      return Icons.sports_esports_rounded;
    } else if (cat.contains('yemek') || cat.contains('kahve')) {
      return Icons.restaurant_rounded;
    }
    return Icons.celebration_rounded;
  }

  String _optimizeUrl(String rawUrl) {
    if (!rawUrl.contains('images.unsplash.com')) return rawUrl;
    final targetW = cacheWidth <= 600 ? 500 : 900;
    return rawUrl.replaceAll(RegExp(r'w=\d+'), 'w=$targetW');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final raw = (imageUrl != null && imageUrl!.trim().isNotEmpty)
        ? imageUrl!.trim()
        : defaultUrlForCategory(category, width: cacheWidth <= 600 ? 500 : 900);

    if (!raw.startsWith('http')) {
      return _buildFallback();
    }

    final resolvedUrl = _optimizeUrl(raw);

    return CachedNetworkImage(
      imageUrl: resolvedUrl,
      height: height,
      width: width,
      fit: fit,
      memCacheWidth: cacheWidth,
      maxWidthDiskCache: cacheWidth,
      fadeInDuration: const Duration(milliseconds: 180),
      placeholder: (_, _) => Container(
        height: height,
        width: width,
        color: isDark ? const Color(0xFF262223) : Colors.grey.shade200,
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: _primaryColor.withValues(alpha: 0.45),
            ),
          ),
        ),
      ),
      errorWidget: (_, _, _) => _buildFallback(),
    );
  }

  Widget _buildFallback() {
    if (fallbackAssetPath != null) {
      return Image.asset(
        fallbackAssetPath!,
        height: height,
        width: width,
        fit: fit,
      );
    }

    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [_primaryColor, _primaryColor.withValues(alpha: 0.7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Icon(
          iconForCategory(category),
          color: Colors.white70,
          size: fallbackIconSize,
        ),
      ),
    );
  }
}
