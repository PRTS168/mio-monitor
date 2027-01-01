import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../state/mio_store.dart';
import '../ui/mio_widgets.dart';

/// 开源许可（分支 LicenseScreen 独立整页）
class LicensePage extends StatefulWidget {
  const LicensePage({super.key, required this.store});

  final MioStore store;

  @override
  State<LicensePage> createState() => _LicensePageState();
}

class _LicensePageState extends State<LicensePage> {
  String _licenseText = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadLicenses();
  }

  Future<String> _tryLoad(List<String> paths) async {
    for (final p in paths) {
      try {
        final s = await rootBundle.loadString(p);
        if (s.isNotEmpty) return s;
      } catch (_) {}
    }
    return '';
  }

  Future<void> _loadLicenses() async {
    final gpl = await _tryLoad(const [
      'assets/licenses/GPL-3.0.txt',
      'packages/mio_ui/assets/licenses/GPL-3.0.txt',
    ]);
    final notice = await _tryLoad(const [
      'assets/licenses/NOTICE.txt',
      'packages/mio_ui/assets/licenses/NOTICE.txt',
    ]);
    final third = await _tryLoad(const [
      'assets/licenses/THIRD_PARTY_NOTICES.md',
      'packages/mio_ui/assets/licenses/THIRD_PARTY_NOTICES.md',
    ]);
    final fonts = await _tryLoad(const [
      'assets/licenses/FONTS-OFL.txt',
      'packages/mio_ui/assets/licenses/FONTS-OFL.txt',
    ]);
    final apache = await _tryLoad(const [
      'assets/licenses/APACHE-2.0.txt',
      'packages/mio_ui/assets/licenses/APACHE-2.0.txt',
    ]);
    final bsd = await _tryLoad(const [
      'assets/licenses/BSD-3-Clause.txt',
      'packages/mio_ui/assets/licenses/BSD-3-Clause.txt',
    ]);
    if (mounted) {
      setState(() {
        _licenseText = [
          if (notice.isNotEmpty) notice,
          if (third.isNotEmpty) third,
          if (gpl.isNotEmpty) '=== GNU GENERAL PUBLIC LICENSE v3.0 ===\n\n$gpl',
          if (apache.isNotEmpty) '=== APACHE LICENSE 2.0 ===\n\n$apache',
          if (bsd.isNotEmpty) '=== BSD 3-CLAUSE LICENSES ===\n\n$bsd',
          if (fonts.isNotEmpty)
            '=== BUNDLED FONTS · SIL OPEN FONT LICENSE 1.1 ===\n\n$fonts',
        ].join('\n\n');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return MioPageScaffold(
      title: '开源许可',
      store: widget.store,
      children: [
        SectionCard(
          title: '许可证说明',
          subtitle: 'GNU General Public License v3.0 · 字体 SIL OFL 1.1',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mio 澪（Mio Monitor）现按 GPL-3.0 许可证开源发布。界面视觉与动效基于 FlClash 的 prism_ui（GPL-3.0）构建，保留原项目 MIT 许可部分之原始版权声明（Copyright (c) 2026 A41 Probe Authors）。',
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: scheme.onSurface, height: 1.5),
              ),
              const SizedBox(height: 12),
              const InfoRow(label: '本项目许可证', value: 'GPL-3.0'),
              const InfoRow(label: 'prism_ui 许可证', value: 'GPL-3.0'),
              const InfoRow(label: 'FlClash 上游', value: 'GPL-3.0'),
              const InfoRow(label: '原 Mio Monitor', value: 'MIT'),
              const InfoRow(label: '内置字体', value: 'SIL OFL 1.1'),
            ],
          ),
        ),
        if (_loading)
          const SectionCard(title: '许可文本加载中', child: LinearProgressIndicator())
        else
          SectionCard(
            title: '第三方声明与许可全文',
            child: SelectableText(
              _licenseText.isEmpty ? '未找到随包附带的许可文本文件。' : _licenseText,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurface, height: 1.4),
            ),
          ),
      ],
    );
  }
}
