import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/features/settings/widgets/settings_draft.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';

/// 嵌入搜索 section: reserved embedding-search config (设置 → AI 设置 →
/// 嵌入搜索). The fields only show while the toggle is on; values persist
/// with the AI config even though the feature is still in development.
class EmbeddingSection extends StatefulWidget {
  const EmbeddingSection({super.key, required this.draft});

  final SettingsDraft draft;

  @override
  State<EmbeddingSection> createState() => _EmbeddingSectionState();
}

class _EmbeddingSectionState extends State<EmbeddingSection> {
  SettingsDraft get _draft => widget.draft;

  @override
  Widget build(BuildContext context) {
    return SettingsSection(
      title: '嵌入搜索',
      icon: LucideIcons.waypoints,
      description: '语义检索，功能开发中；此处先保存配置',
      children: [
        SettingsSwitchRow(
          title: '启用嵌入搜索',
          description: '使用第三方 embedding 模型将书页向量化并存入向量数据库',
          value: _draft.embeddingEnabled,
          onChanged: (v) => setState(() => _draft.embeddingEnabled = v),
        ),
        if (_draft.embeddingEnabled) ...[
          SettingsTextField(
            controller: _draft.embeddingBaseUrl,
            label: 'Embedding Base URL',
            hint: 'https://api.openai.com/v1',
          ),
          SettingsTextField(
            controller: _draft.embeddingApiKey,
            label: 'Embedding API Key',
            hint: 'sk-...',
            obscure: true,
          ),
          SettingsTextField(
            controller: _draft.embeddingModel,
            label: 'Embedding 模型 ID',
            hint: 'text-embedding-3-small',
          ),
          SettingsTextField(
            controller: _draft.vectorDbUrl,
            label: '向量数据库 URL',
            hint: '如 https://xxx.qdrant.io 或本地 http://localhost:6333',
          ),
          SettingsTextField(
            controller: _draft.vectorDbApiKey,
            label: '向量数据库 Key',
            hint: '留空 = 无需鉴权',
            obscure: true,
          ),
          SettingsTextField(
            controller: _draft.vectorDbCollection,
            label: '集合名称',
            hint: 'zhiyue',
          ),
        ],
      ],
    );
  }
}