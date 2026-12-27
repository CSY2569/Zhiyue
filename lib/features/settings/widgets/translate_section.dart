import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/widgets/text_input_dialog.dart';
import 'package:rbwa/features/settings/widgets/settings_draft.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';

/// 翻译 section: the shared translation target language (划词翻译与对照阅读
/// 共用). Built-in 中文 / 英文 / 中英互译 chips plus any languages the user
/// added, and a "+ 添加语言" entry (设置 → AI 设置 → 翻译). Custom languages
/// appear as chips alongside the built-ins.
class TranslateSection extends StatefulWidget {
  const TranslateSection({super.key, required this.draft});

  final SettingsDraft draft;

  @override
  State<TranslateSection> createState() => _TranslateSectionState();
}

class _TranslateSectionState extends State<TranslateSection> {
  SettingsDraft get _draft => widget.draft;

  @override
  Widget build(BuildContext context) {
    return SettingsSection(
      title: '翻译',
      icon: LucideIcons.languages,
      description: '划词翻译与对照阅读共用此目标语言',
      children: [_targetLangPicker()],
    );
  }

  Widget _targetLangPicker() {
    const builtins = ['中文', '英文', '中英互译'];
    final options = [...builtins, ..._draft.customLangs];
    return SettingsControlRow(
      title: '目标语言',
      topPadding: 2,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final lang in options)
            ChoiceChip(
              label: Text(lang),
              selected: _draft.targetLang == lang,
              onSelected: (_) => setState(() => _draft.targetLang = lang),
            ),
          ActionChip(
            avatar: const Icon(LucideIcons.plus, size: 16),
            label: const Text('添加语言'),
            onPressed: _addCustomLang,
          ),
        ],
      ),
    );
  }

  /// Prompt for a new target language and select it (设置 → AI 设置 → 翻译).
  Future<void> _addCustomLang() async {
    final name = await showTextInputDialog(
      context,
      title: '添加翻译语言',
      label: '语言名称',
      hint: '如 日文 / Français',
      confirmLabel: '添加',
    );
    if (name == null || name.isEmpty || !mounted) return;
    setState(() {
      if (!_draft.customLangs.contains(name)) _draft.customLangs.add(name);
      _draft.targetLang = name;
    });
  }
}