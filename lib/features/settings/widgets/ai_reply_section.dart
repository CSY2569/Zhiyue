import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/widgets/app_focus_ring.dart';
import 'package:rbwa/features/settings/widgets/settings_draft.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';
import 'package:rbwa/src/rust/models/ai.dart';

/// AI 回复 section: book-context history window, reasoning mode, temperature
/// and the prompt-template picker (built-in editable templates + named
/// custom templates). The two sliders and every chip flip setState here
/// only -- dragging them no longer rebuilds the rest of the settings page.
///
/// [loadTemplateText] is the page-level loader (it fills the shared draft's
/// edit box from the user override / cached default / Rust); the page also
/// runs it once after hydration so the selected template's prompt is
/// pre-filled on first entry, even before this section scrolls into view.
class AiReplySection extends StatefulWidget {
  const AiReplySection({
    super.key,
    required this.draft,
    required this.loadTemplateText,
  });

  final SettingsDraft draft;
  final Future<void> Function(String id) loadTemplateText;

  @override
  State<AiReplySection> createState() => _AiReplySectionState();
}

class _AiReplySectionState extends State<AiReplySection> {
  SettingsDraft get _draft => widget.draft;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SettingsSection(
      title: 'AI 回复',
      icon: LucideIcons.messageCircle,
      children: [
        SettingsSwitchRow(
          title: '携带书籍对话上下文',
          description: '每次回复携带本书与 AI 的对话历史（追加提问从本次窗口的第一轮到本次）。关闭后每轮独立回答',
          value: _draft.includeBookHistory,
          onChanged: (v) => setState(() => _draft.includeBookHistory = v),
        ),
        if (_draft.includeBookHistory)
          SettingsControlRow(
            title: '历史窗口',
            description: _draft.historyWindow == 0
                ? '发送全部历史轮次；长对话会不断撑大请求体'
                : '只发送最近 ${_draft.historyWindow} 轮（1 轮 = 一次提问 + 一次回答）',
            child: Slider(
              value: _draft.historyWindow.toDouble(),
              min: 0,
              max: 50,
              divisions: 10,
              label: _draft.historyWindow == 0
                  ? '全部'
                  : '${_draft.historyWindow} 轮',
              onChanged: (v) =>
                  setState(() => _draft.historyWindow = v.round()),
            ),
          ),
        SettingsSwitchRow(
          title: '思考模式',
          description: '按官方 API 发送 reasoning_effort，需使用支持思考的模型（如 o 系列 / GPT-5 / DeepSeek-R1）',
          value: _draft.enableReasoning,
          onChanged: (v) => setState(() => _draft.enableReasoning = v),
        ),
        if (_draft.enableReasoning)
          SettingsControlRow(
            title: '思考等级',
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'low', label: Text('低')),
                ButtonSegment(value: 'medium', label: Text('中')),
                ButtonSegment(value: 'high', label: Text('高')),
              ],
              selected: {_draft.reasoningEffort},
              showSelectedIcon: false,
              onSelectionChanged: (s) =>
                  setState(() => _draft.reasoningEffort = s.first),
            ),
          ),
        SettingsControlRow(
          title: '温度',
          description:
              '随机性（0.0 确定 – 2.0 发散）：${_draft.temperature.toStringAsFixed(1)}',
          child: Slider(
            value: _draft.temperature,
            min: 0,
            max: 2,
            divisions: 20,
            label: _draft.temperature.toStringAsFixed(1),
            onChanged: (v) => setState(() => _draft.temperature = v),
          ),
        ),
        SettingsControlRow(
          title: '提示词模板',
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final t in _templateOptions)
                      ChoiceChip(
                        label: Text(t.label),
                        selected: _draft.promptTemplate == t.id,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => _selectTemplate(t.id),
                      ),
                    for (final t in _draft.savedTemplates)
                      ChoiceChip(
                        label: Text(t.name),
                        selected: _draft.promptTemplate == 'custom' &&
                            _draft.customPrompt.text.trim() == t.text,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => _useSavedTemplate(t),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: '自定义提示词',
                child: _templateChip(
                  '+',
                  _draft.promptTemplate == 'custom',
                  () => _selectTemplate('custom'),
                ),
              ),
            ],
          ),
        ),
        if (_draft.promptTemplate != 'custom') ...[
          SettingsTextField(
            controller: _draft.templateEdit,
            label: '模板提示词（可修改，保存后生效）',
            minLines: 3,
            maxLines: 6,
            onChanged: (v) => _draft.templateEdits[_draft.promptTemplate] = v,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _restoreTemplate,
              icon: const Icon(LucideIcons.rotateCcw, size: 16),
              label: const Text('恢复默认'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        ],
        if (_draft.promptTemplate == 'custom') ...[
          SettingsTextField(
            controller: _draft.customPromptName,
            label: '模板名称（保存后用于选择）',
          ),
          SettingsTextField(
            controller: _draft.customPrompt,
            label: '自定义提示词（作为角色设定，动作指令自动保留）',
            minLines: 3,
            maxLines: 6,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _saveTemplate,
              icon: const Icon(LucideIcons.bookmarkPlus, size: 16),
              label: const Text('保存为模板'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          if (_draft.savedTemplates.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '已保存模板（点击选用，可删除）',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            for (final t in _draft.savedTemplates)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(LucideIcons.fileText, size: 20),
                title: Text(
                  t.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  t.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  icon: const Icon(LucideIcons.trash2, size: 20),
                  tooltip: '删除模板',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(
                    () => _draft.savedTemplates.removeWhere(
                      (x) => x.name == t.name,
                    ),
                  ),
                ),
                onTap: () {
                  _draft.customPrompt.text = t.text;
                  setState(() {});
                },
              ),
          ],
        ],
      ],
    );
  }

  /// One selectable template chip: an [InkWell] over a transparent [Material]
  /// so hover and press feedback come from the framework. Selection only flips
  /// the fill and border colors; a keyboard focus ring follows the chip's
  /// medium radius.
  Widget _templateChip(String label, bool selected, VoidCallback onTap) {
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    final borderRadius = BorderRadius.circular(spec?.radiusMedium ?? 8);
    return AppFocusRing(
      borderRadius: borderRadius,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('settings-template-chip'),
          borderRadius: borderRadius,
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: selected
                  ? theme.colorScheme.primaryContainer
                  : theme.colorScheme.surfaceContainerHighest,
              borderRadius: borderRadius,
              border: Border.all(
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant,
              ),
            ),
            child: Text(label, style: theme.textTheme.labelMedium),
          ),
        ),
      ),
    );
  }

  /// Use a saved custom template: its text becomes the active custom
  /// prompt (and the custom section shows it).
  void _useSavedTemplate(CustomPrompt t) {
    _draft.customPrompt.text = t.text;
    setState(() => _draft.promptTemplate = 'custom');
  }

  /// Pick a template chip: the built-in ones show their (editable) text;
  /// the default text loads from Rust on first selection.
  void _selectTemplate(String id) {
    setState(() {
      _draft.promptTemplate = id;
      _draft.templateEdit.text =
          _draft.templateEdits[id] ?? _draft.templateDefaults[id] ?? '';
    });
    widget.loadTemplateText(id);
  }

  /// Drop the user edit of the current template (back to the built-in).
  void _restoreTemplate() {
    final id = _draft.promptTemplate;
    setState(() {
      _draft.templateEdits.remove(id);
      _draft.templateEdit.text = _draft.templateDefaults[id] ?? '';
    });
    widget.loadTemplateText(id);
  }

  /// Save the current custom prompt as a named template (同名覆盖).
  void _saveTemplate() {
    final name = _draft.customPromptName.text.trim();
    final text = _draft.customPrompt.text.trim();
    if (name.isEmpty || text.isEmpty) return;
    setState(() {
      _draft.savedTemplates.removeWhere((t) => t.name == name);
      _draft.savedTemplates.add(CustomPrompt(name: name, text: text));
    });
  }
}

/// The selectable prompt templates (id -> label), shown as a chip row.
const _templateOptions = [
  (id: 'general', label: '通用'),
  (id: 'academic', label: '学术论文'),
  (id: 'novel', label: '小说文学'),
  (id: 'tech', label: '技术文档'),
  (id: 'language', label: '外语学习'),
  (id: 'historical', label: '历史文献'),
  (id: 'legal', label: '法律文书'),
  (id: 'classical', label: '文言文'),
  (id: 'ai', label: 'AI 技术'),
];
