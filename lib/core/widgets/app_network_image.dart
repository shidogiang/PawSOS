import 'package:flutter/material.dart';

/// Widget hiển thị ảnh mạng an toàn dùng chung toàn hệ thống (SRP).
/// - Tự động kiểm tra URL rỗng / không hợp lệ.
/// - Có `errorBuilder` và `loadingBuilder` tương thích Light & Dark Mode.
/// - Không bao giờ làm văng khung đỏ hoặc crash UI khi mạng yếu / ảnh bị xóa.
class AppNetworkImage extends StatelessWidget {
  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final IconData fallbackIcon;
  final double fallbackIconSize;

  const AppNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.fallbackIcon = Icons.pets_outlined,
    this.fallbackIconSize = 26,
  });

  static bool isValidHttpUrl(String? value) {
    if (value == null) return false;
    final trimmed = value.trim();
    return trimmed.startsWith('http://') || trimmed.startsWith('https://');
  }

  Widget _buildFallback(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: width,
      height: height,
      color: theme.colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        fallbackIcon,
        size: fallbackIconSize,
        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = url?.trim();
    final child = !isValidHttpUrl(trimmed)
        ? _buildFallback(context)
        : Image.network(
            trimmed!,
            width: width,
            height: height,
            fit: fit,
            loadingBuilder: (ctx, img, progress) {
              if (progress == null) return img;
              final theme = Theme.of(ctx);
              return Container(
                width: width,
                height: height,
                color: theme.colorScheme.surfaceContainerHighest,
                alignment: Alignment.center,
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.primary.withValues(alpha: 0.7),
                  ),
                ),
              );
            },
            errorBuilder: (ctx, _, _) => _buildFallback(ctx),
          );

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: child);
    }
    return child;
  }
}
