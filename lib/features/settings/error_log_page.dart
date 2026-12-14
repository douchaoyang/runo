import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/error/field_error_log.dart';

/// 上车问题记录：历史错误可复制 / 分享导出
class ErrorLogPage extends StatelessWidget {
  const ErrorLogPage({super.key});

  Future<void> _copyAll(BuildContext context, FieldErrorLog log) async {
    await Clipboard.setData(ClipboardData(text: log.exportAll()));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已复制全部问题记录'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _shareAll(BuildContext context, FieldErrorLog log) async {
    final text = log.exportAll();
    final box = context.findRenderObject() as RenderBox?;
    await Share.share(
      text,
      subject: '鲁诺行车-问题记录',
      sharePositionOrigin: box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size,
    );
  }

  @override
  Widget build(BuildContext context) {
    final log = context.watch<FieldErrorLog>();
    return Scaffold(
      appBar: AppBar(
        title: Text('问题记录 (${log.count})'),
        actions: [
          IconButton(
            tooltip: '复制全部',
            onPressed: log.count == 0 ? null : () => _copyAll(context, log),
            icon: const Icon(Icons.copy_all),
          ),
          IconButton(
            tooltip: '分享导出',
            onPressed: log.count == 0 ? null : () => _shareAll(context, log),
            icon: const Icon(Icons.ios_share),
          ),
          IconButton(
            tooltip: '清空',
            onPressed: log.count == 0
                ? null
                : () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('清空问题记录？'),
                        content: const Text('将删除本机保存的全部错误记录。'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('取消'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('清空'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) await log.clearAll();
                  },
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: log.entries.isEmpty
          ? const Center(child: Text('暂无记录。出错时会自动写入并置顶提示。'))
          : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: log.entries.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final e = log.entries[index];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                e.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: '复制本条',
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: e.copyText),
                                );
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('已复制'),
                                    duration: Duration(seconds: 2),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.copy, size: 20),
                            ),
                          ],
                        ),
                        Text(
                          e.at.toString().split('.').first,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 6),
                        SelectableText(e.detail),
                        if (e.contextLabel != null) ...[
                          const SizedBox(height: 4),
                          Text('场景: ${e.contextLabel}'),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
