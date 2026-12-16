import 'package:flutter/material.dart';

/// 统一的轻提示（下载成功 / 同步成功 / 复制成功等共用）。
void showToast(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
  );
}
