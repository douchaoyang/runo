import 'package:flutter/material.dart';

/// 顶部状态栏、底部 Tab 栏、列表刷新栏共用的背景色。
Color barBackgroundColor(BuildContext context) =>
    Theme.of(context).colorScheme.surfaceContainer;
