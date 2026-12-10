import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// 作者 / 版本信息：同一行，「@组长」即 GitHub 仓库链接
class AppAboutFooter extends StatefulWidget {
  const AppAboutFooter({super.key});

  static const author = '组长';
  static const githubUrl = 'https://github.com/douchaoyang/runo';

  @override
  State<AppAboutFooter> createState() => _AppAboutFooterState();
}

class _AppAboutFooterState extends State<AppAboutFooter> {
  String _versionLabel = '…';
  late final TapGestureRecognizer _githubTap;

  @override
  void initState() {
    super.initState();
    _githubTap = TapGestureRecognizer()..onTap = _openGithub;
    _loadVersion();
  }

  @override
  void dispose() {
    _githubTap.dispose();
    super.dispose();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _versionLabel = info.version;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _versionLabel = 'v—v');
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
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final linkStyle = style?.copyWith(
      color: theme.colorScheme.primary,
      decoration: TextDecoration.underline,
      decorationColor: theme.colorScheme.primary,
    );

    return Text.rich(
      TextSpan(
        style: style,
        children: [
          const TextSpan(text: 'Author@'),
          TextSpan(
            text: AppAboutFooter.author,
            style: linkStyle,
            recognizer: _githubTap,
          ),
          TextSpan(text: ' $_versionLabel'),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}
