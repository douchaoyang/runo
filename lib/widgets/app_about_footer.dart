import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// 作者 / GitHub / 版本信息
class AppAboutFooter extends StatefulWidget {
  const AppAboutFooter({super.key, this.compact = false});

  final bool compact;

  static const author = '@组长';
  static const githubUrl = 'https://github.com/douchaoyang/runo';

  @override
  State<AppAboutFooter> createState() => _AppAboutFooterState();
}

class _AppAboutFooterState extends State<AppAboutFooter> {
  String _versionLabel = '…';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _versionLabel = 'v${info.version} (${info.buildNumber})';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _versionLabel = 'v—');
    }
  }

  Future<void> _openGithub() async {
    final uri = Uri.parse(AppAboutFooter.githubUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );
    final gap = widget.compact ? 2.0 : 4.0;

    return Column(
      children: [
        Text('作者 ${AppAboutFooter.author}', style: style, textAlign: TextAlign.center),
        SizedBox(height: gap),
        InkWell(
          onTap: _openGithub,
          child: Text(
            AppAboutFooter.githubUrl,
            style: style?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              decoration: TextDecoration.underline,
              decorationColor: Theme.of(context).colorScheme.primary,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        SizedBox(height: gap),
        Text('版本 $_versionLabel', style: style, textAlign: TextAlign.center),
      ],
    );
  }
}
