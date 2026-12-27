import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/features/settings/widgets/settings_draft.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';

/// 服务与模型 section: protocol, Base URL / Key / model and the vision
/// override. [onApiKeyEdited] notifies the page that the save gate must be
/// re-evaluated (a lightweight ValueNotifier update, no page rebuild); the
/// key field itself repaints through its controller, so typing here does
/// not rebuild even this section.
class ServiceModelSection extends StatefulWidget {
  const ServiceModelSection({
    super.key,
    required this.draft,
    required this.onApiKeyEdited,
  });

  final SettingsDraft draft;
  final VoidCallback onApiKeyEdited;

  @override
  State<ServiceModelSection> createState() => _ServiceModelSectionState();
}

class _ServiceModelSectionState extends State<ServiceModelSection> {
  SettingsDraft get _draft => widget.draft;

  @override
  Widget build(BuildContext context) {
    return SettingsSection(
      title: '服务与模型',
      icon: LucideIcons.bot,
      children: [
        SettingsControlRow(
          title: 'API 协议',
          description: _draft.apiProtocol == 'responses'
              ? 'Responses API：OpenAI 新协议，兼容 o 系列 / GPT-5；失败会自动回退'
              : 'Chat Completions：兼容范围最广（默认）',
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'chat_completions',
                label: Text('Chat'),
                icon: Icon(LucideIcons.messagesSquare, size: 16),
              ),
              ButtonSegment(
                value: 'responses',
                label: Text('Responses'),
                icon: Icon(LucideIcons.sparkles, size: 16),
              ),
            ],
            selected: {_draft.apiProtocol},
            showSelectedIcon: false,
            onSelectionChanged: (s) =>
                setState(() => _draft.apiProtocol = s.first),
          ),
        ),
        SettingsTextField(
          controller: _draft.baseUrl,
          label: 'API Base URL',
          hint: 'https://api.openai.com/v1',
        ),
        SettingsTextField(
          controller: _draft.apiKey,
          label: 'API Key',
          hint: 'sk-...',
          obscure: true,
          onChanged: (_) => widget.onApiKeyEdited(), // re-evaluate save gate
        ),
        SettingsTextField(
          controller: _draft.textModel,
          label: '模型 ID',
          hint: 'gpt-4o-mini',
        ),
        SettingsControlRow(
          title: '模型能力',
          description: '勾选「图片」表示该模型可识图（多模态），否则将单独配置视觉模型',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const FilterChip(
                label: Text('文本'),
                selected: true,
                onSelected: null, // text support is always required
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('图片'),
                selected: _draft.supportsVision,
                onSelected: (v) => setState(() => _draft.supportsVision = v),
              ),
            ],
          ),
        ),
        if (!_draft.supportsVision) ...[
          const SettingsSubLabel('视觉配置（通用模型不支持图片时使用）'),
          SettingsTextField(
            controller: _draft.visionBaseUrl,
            label: '视觉 Base URL',
            hint: '留空 = 使用通用配置',
          ),
          SettingsTextField(
            controller: _draft.visionApiKey,
            label: '视觉 API Key',
            hint: '留空 = 使用通用 Key',
            obscure: true,
          ),
          SettingsTextField(
            controller: _draft.visionModel,
            label: '视觉模型',
            hint: 'gpt-4o / qwen-vl-max 等',
          ),
        ],
      ],
    );
  }
}