import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'field_error_log.dart';

/// 顶部常驻错误条：不自动消失，可复制全文，手动关闭
class StickyErrorBannerHost extends StatelessWidget {
  const StickyErrorBannerHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: SafeArea(
            bottom: false,
            child: Consumer<FieldErrorLog>(
              builder: (context, log, _) {
                final entry = log.activeBanner;
                if (entry == null) return const SizedBox.shrink();
                return _StickyErrorBanner(
                  entry: entry,
                  onClose: log.dismissBanner,
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _StickyErrorBanner extends StatelessWidget {
  const _StickyErrorBanner({
    required this.entry,
    required this.onClose,
  });

  final FieldErrorEntry entry;
  final VoidCallback onClose;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: entry.copyText));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已复制到剪贴板'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      elevation: 8,
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: scheme.onErrorContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: scheme.onErrorContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    entry.detail,
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onErrorContainer.withValues(alpha: 0.95),
                    ),
                  ),
                  if (entry.contextLabel != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '场景: ${entry.contextLabel}',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onErrorContainer.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: '复制',
              onPressed: () => _copy(context),
              icon: Icon(Icons.copy, color: scheme.onErrorContainer),
            ),
            IconButton(
              tooltip: '关闭',
              onPressed: onClose,
              icon: Icon(Icons.close, color: scheme.onErrorContainer),
            ),
          ],
        ),
      ),
    );
  }
}
