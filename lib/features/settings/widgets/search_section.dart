import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/features/settings/widgets/settings_draft.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';

/// 搜索 section: web-search toggle, backend choice (built-in server search
/// vs the DeepSeek Tools API) and the per-backend options. All edits stay
/// in the shared draft until the page's save button persists them.
class SearchSection extends StatefulWidget {
  const SearchSection({super.key, required this.draft});

  final SettingsDraft draft;

  @override
  State<SearchSection> createState() => _SearchSectionState();
}

class _SearchSectionState extends State<SearchSection> {
  SettingsDraft get _draft => widget.draft;

  @override
  Widget build(BuildContext context) {
    return SettingsSection(
      title: '搜索',
      icon: LucideIcons.globe,
      children: [
        SettingsSwitchRow(
          title: '联网搜索',
          description: '开启后搜索动作先联网检索，再让模型基于真实结果作答',
          value: _draft.webSearch,
          onChanged: (v) => setState(() => _draft.webSearch = v),
        ),
        SettingsControlRow(
          title: '搜索方式',
          description: _draft.searchMode == 'builtin'
              ? '内置搜索：由 DeepSeek 服务端联网检索并直接作答，使用上方通用 Base URL / Key / 模型'
              : 'DeepSeek 搜索：调用 DeepSeek 搜索接口获取真实网页，再把结果作为不可信资料交给模型；Key 留空时复用上方通用 API Key',
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'builtin',
                label: Text('内置搜索'),
                icon: Icon(LucideIcons.languages, size: 16),
              ),
              ButtonSegment(
                value: 'deepseek',
                label: Text('DeepSeek 搜索'),
                icon: Icon(LucideIcons.puzzle, size: 16),
              ),
            ],
            selected: {_draft.searchMode},
            showSelectedIcon: false,
            onSelectionChanged: (s) =>
                setState(() => _draft.searchMode = s.first),
          ),
        ),
        if (_draft.searchMode == 'builtin')
          SettingsControlRow(
            title: '内置搜索协议',
            description: _draft.searchBuiltinProtocol == 'anthropic'
                ? 'Anthropic Messages 协议：DeepSeek 的内置搜索走此协议'
                : 'Responses 协议：适用于支持 web_search 工具的服务（如 OpenAI）；DeepSeek 会静默忽略该工具，请改用 Anthropic',
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'responses',
                  label: Text('Responses'),
                ),
                ButtonSegment(
                  value: 'anthropic',
                  label: Text('Anthropic'),
                ),
              ],
              selected: {_draft.searchBuiltinProtocol},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(
                () => _draft.searchBuiltinProtocol = s.first,
              ),
            ),
          ),
        if (_draft.searchMode == 'deepseek') ...[
          SettingsTextField(
            controller: _draft.searchBaseUrl,
            label: 'DeepSeek API 基地址',
            hint: '如 https://api.deepseek.com；留空 = 官方地址',
          ),
          SettingsTextField(
            controller: _draft.searchApiKey,
            label: '搜索 API Key',
            hint: '留空 = 复用上方通用 API Key',
            obscure: true,
          ),
          SettingsSwitchRow(
            title: '抓取网页正文',
            description: '搜索后抓取前 3 条结果的正文，回答更深入但更慢；单页失败自动退回摘要',
            value: _draft.searchFetchPages,
            onChanged: (v) => setState(() => _draft.searchFetchPages = v),
          ),
        ],
      ],
    );
  }
}