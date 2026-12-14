import 'dart:typed_data';

import 'package:team_basket/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Web + Android 공통 미디어 미리보기 항목 (`dart:io` 미사용, `Uint8List` / URL 기반).
@immutable
class MediaPreviewItem {
  const MediaPreviewItem({
    this.url,
    this.bytes,
    this.type = 'image',
    this.name = '',
  });

  final String? url;
  final Uint8List? bytes;
  final String type;
  final String name;

  bool get isVideo => type.toLowerCase().startsWith('video');
}

/// 카드 및 모달에서 사용하는 이미지/영상 썸네일 미리보기 그리드.
class MediaPreviewGrid extends StatelessWidget {
  const MediaPreviewGrid({
    super.key,
    required this.items,
    this.itemSize = 80,
    this.onRemove,
    this.onTapItem,
  });

  final List<MediaPreviewItem> items;
  final double itemSize;
  final ValueChanged<int>? onRemove;
  final ValueChanged<MediaPreviewItem>? onTapItem;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final c = context.icfColors;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < items.length; i++)
          _MediaThumbnailTile(
            item: items[i],
            size: itemSize,
            borderColor: c.border,
            onTap: () {
              if (onTapItem != null) {
                onTapItem!(items[i]);
              } else {
                MediaLightboxDialog.show(context, items[i]);
              }
            },
            onRemove: onRemove != null ? () => onRemove!(i) : null,
          ),
      ],
    );
  }
}

class _MediaThumbnailTile extends StatelessWidget {
  const _MediaThumbnailTile({
    required this.item,
    required this.size,
    required this.borderColor,
    required this.onTap,
    this.onRemove,
  });

  final MediaPreviewItem item;
  final double size;
  final Color borderColor;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black87,
                  border: Border.all(color: borderColor),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _buildThumbnail(),
              ),
            ),
          ),
          if (item.isVideo)
            IgnorePointer(
              child: Center(
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
            ),
          if (onRemove != null)
            Positioned(
              top: 3,
              right: 3,
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.78),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 14,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildThumbnail() {
    if (item.isVideo) {
      return const Center(
        child: Icon(Icons.videocam_outlined, color: Colors.white54, size: 28),
      );
    }
    if (item.bytes != null) {
      return Image.memory(
        item.bytes!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _brokenPlaceholder(),
      );
    }
    if (item.url != null && item.url!.isNotEmpty) {
      return Image.network(
        item.url!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _brokenPlaceholder(),
      );
    }
    return _brokenPlaceholder();
  }

  Widget _brokenPlaceholder() {
    return const Center(
      child: Icon(
        Icons.broken_image_outlined,
        color: Colors.white54,
        size: 24,
      ),
    );
  }
}

/// 이미지 확대 보기 및 영상 외부 열기용 라이트박스 모달.
class MediaLightboxDialog extends StatelessWidget {
  const MediaLightboxDialog({super.key, required this.item});

  final MediaPreviewItem item;

  static Future<void> show(BuildContext context, MediaPreviewItem item) {
    return showDialog<void>(
      context: context,
      builder: (_) => MediaLightboxDialog(item: item),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final title = item.name.isNotEmpty
        ? item.name
        : (item.isVideo ? '첨부 동영상' : '첨부 이미지');

    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      backgroundColor: c.surfaceSolid,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960, maxHeight: 760),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: c.bg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                border: Border(bottom: BorderSide(color: c.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: '닫기',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: _buildBody(context, c),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, IcfColors c) {
    if (item.isVideo) {
      final hasUrl = item.url != null && item.url!.isNotEmpty;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.play_circle_outline_rounded, size: 64, color: c.primary),
            const SizedBox(height: 12),
            Text(
              hasUrl ? '동영상은 외부 플레이어 또는 새 탭에서 재생할 수 있습니다.' : '업로드 대기 중인 동영상입니다.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (hasUrl) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () async {
                  final uri = Uri.tryParse(item.url!);
                  if (uri != null) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('동영상 열기'),
              ),
            ],
          ],
        ),
      );
    }

    Widget imageWidget;
    if (item.bytes != null) {
      imageWidget = Image.memory(item.bytes!, fit: BoxFit.contain);
    } else if (item.url != null && item.url!.isNotEmpty) {
      imageWidget = Image.network(
        item.url!,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Center(
          child: Text(
            '이미지를 불러올 수 없습니다.',
            style: TextStyle(color: c.textSecondary),
          ),
        ),
      );
    } else {
      imageWidget = Center(
        child: Text(
          '표시할 이미지가 없습니다.',
          style: TextStyle(color: c.textSecondary),
        ),
      );
    }

    return InteractiveViewer(
      minScale: 0.5,
      maxScale: 4.0,
      child: Center(child: imageWidget),
    );
  }
}
