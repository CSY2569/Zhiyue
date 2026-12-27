import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/layout_breakpoints.dart';
import 'package:rbwa/core/widgets/page_header.dart';
import 'package:rbwa/data/repositories/ai_repository.dart';
import 'package:rbwa/features/ai/providers/ai_config_provider.dart';
import 'package:rbwa/features/bilingual/widgets/translation_settings_section.dart';
import 'package:rbwa/features/settings/widgets/ai_reply_section.dart';
import 'package:rbwa/features/settings/widgets/appearance_section.dart';
import 'package:rbwa/features/settings/widgets/embedding_section.dart';
import 'package:rbwa/features/settings/widgets/reader_section.dart';
import 'package:rbwa/features/settings/widgets/search_section.dart';
import 'package:rbwa/features/settings/widgets/service_model_section.dart';
import 'package:rbwa/features/settings/widgets/settings_draft.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';
import 'package:rbwa/features/settings/widgets/translate_section.dart';
import 'package:rbwa/src/rust/models/ai.dart';

/// Settings page (FEATURES §6.1, §8.2).
///
/// Theme + AI config (BYOK). The page is a thin shell: each card is an
/// independent section widget that reads/mutates the shared [SettingsDraft]
/// and setStates only itself, so a keystroke or slider drag rebuilds just
/// the section it happened in. The draft lives here (not in the sections)
/// because the ListView mounts sections lazily -- unsaved edits must survive
/// a section scrolling out of the cache extent, and save reads every field.
///
/// The AI section keeps its edits in the draft until the user saves; the
/// save button is enabled once the API key is non-empty
/// (FLUTTER_UI_MIGRATION 4.3). The gate is a pair of [ValueNotifier]s that
/// only the save button listens to -- typing the key never rebuilds the page.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  late final SettingsDraft _draft;

  /// Save gate: whether the API key is non-empty. Updated from the key
  /// field's onChanged without a page rebuild.
  final _apiKeyReady = ValueNotifier<bool>(false);

  /// Whether a save is in flight (the button shows 保存中… and disables).
  final _saving = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    _draft = SettingsDraft();
    // The config provider is kept alive app-wide, so it may already hold
    // data when the page is (re)opened.
    _hydrateFrom(ref.read(aiConfigProvider).valueOrNull);
  }

  @override
  void dispose() {
    _draft.dispose();
    _apiKeyReady.dispose();
    _saving.dispose();
    super.dispose();
  }

  /// Fold the persisted config into the draft once it arrives -- outside
  /// build (initState / provider listener), never as a build side effect.
  /// Returns whether this call hydrated, so the listener can rebuild the
  /// sections already mounted with the filled-in values.
  bool _hydrateFrom(AiConfig? config) {
    if (config == null || !_draft.hydrate(config)) return false;
    _apiKeyReady.value = _draft.apiKey.text.trim().isNotEmpty;
    // Populate the edit box with the selected built-in template's prompt.
    // Without this the box stays empty on first entry and only fills in
    // after the user re-clicks the chip. Deferred past the build phase so we
    // do not mutate the controller while the tree is building.
    final initialTemplate = _draft.promptTemplate;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadTemplateText(initialTemplate);
    });
    return true;
  }

  /// Fill the template edit box for [id]: the user's override wins, else the
  /// cached built-in text, else it is fetched from Rust (async). Only applies
  /// when [id] is still the selected template.
  Future<void> _loadTemplateText(String id) async {
    if (id == 'custom') return;
    final override = _draft.templateEdits[id];
    if (override != null) {
      _draft.templateEdit.text = override;
      return;
    }
    final cached = _draft.templateDefaults[id];
    if (cached != null) {
      if (_draft.promptTemplate == id) _draft.templateEdit.text = cached;
      return;
    }
    final text = await ref.read(aiRepositoryProvider).templateDefaultText(id);
    if (!mounted || _draft.promptTemplate != id) return;
    _draft.templateDefaults[id] = text;
    _draft.templateEdit.text = _draft.templateEdits[id] ?? text;
  }

  Future<void> _save() async {
    _saving.value = true;
    final config = AiConfig(
      baseUrl: _draft.baseUrl.text.trim(),
      apiKey: _draft.apiKey.text.trim(),
      textModel: _draft.textModel.text.trim(),
      visionModel: _draft.visionModel.text.trim(),
      visionBaseUrl: _draft.visionBaseUrl.text.trim().isEmpty
          ? null
          : _draft.visionBaseUrl.text.trim(),
      visionApiKey: _draft.visionApiKey.text.trim().isEmpty
          ? null
          : _draft.visionApiKey.text.trim(),
      translateTargetLang: _draft.targetLang.trim().isEmpty
          ? '中文'
          : _draft.targetLang.trim(),
      translateCustomLangs: _draft.customLangs,
      modelSupportsVision: _draft.supportsVision,
      searchBaseUrl: _draft.searchBaseUrl.text.trim().isEmpty
          ? null
          : _draft.searchBaseUrl.text.trim(),
      searchApiKey: _draft.searchApiKey.text.trim().isEmpty
          ? null
          : _draft.searchApiKey.text.trim(),
      searchUseBuiltin: _draft.searchMode == 'builtin',
      searchBuiltinProtocol: _draft.searchBuiltinProtocol,
      searchThirdPartyProtocol:
          _draft.searchMode == 'deepseek' ? 'deepseek' : 'bocha',
      searchFetchPages:
          _draft.searchMode == 'deepseek' && _draft.searchFetchPages ? 3 : 0,
      webSearchEnabled: _draft.webSearch,
      apiProtocol: _draft.apiProtocol,
      ocrMode: _draft.ocrMode,
      includeBookHistory: _draft.includeBookHistory,
      historyWindow: _draft.historyWindow,
      enableReasoning: _draft.enableReasoning,
      reasoningEffort: _draft.reasoningEffort,
      temperature: _draft.temperature,
      promptTemplate: _draft.promptTemplate,
      customPrompt: _draft.customPrompt.text.trim(),
      customPrompts: _draft.savedTemplates,
      templateOverrides: _draft.templateEdits,
      embeddingEnabled: _draft.embeddingEnabled,
      embeddingBaseUrl: _draft.embeddingBaseUrl.text.trim().isEmpty
          ? null
          : _draft.embeddingBaseUrl.text.trim(),
      embeddingApiKey: _draft.embeddingApiKey.text.trim().isEmpty
          ? null
          : _draft.embeddingApiKey.text.trim(),
      embeddingModel: _draft.embeddingModel.text.trim(),
      vectorDbUrl: _draft.vectorDbUrl.text.trim().isEmpty
          ? null
          : _draft.vectorDbUrl.text.trim(),
      vectorDbApiKey: _draft.vectorDbApiKey.text.trim().isEmpty
          ? null
          : _draft.vectorDbApiKey.text.trim(),
      vectorDbCollection: _draft.vectorDbCollection.text.trim(),
    );
    final ok = await ref.read(aiConfigProvider.notifier).save(config);
    if (!mounted) return;
    _saving.value = false;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(ok ? 'AI 配置已保存' : '保存失败，请重试')));
  }

  @override
  Widget build(BuildContext context) {
    // Hydrate once when the persisted config lands; the setState propagates
    // the filled draft to the sections already mounted. Later state writes
    // (e.g. after a successful save) never re-hydrate -- the draft keeps the
    // user's edits, exactly like the old `_loaded` guard.
    ref.listen(aiConfigProvider, (prev, next) {
      if (_hydrateFrom(next.valueOrNull)) setState(() {});
    });

    final compact = isCompactWidth(MediaQuery.sizeOf(context).width);
    final side = compact ? 16.0 : 24.0;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: EdgeInsets.fromLTRB(side, 16, side, 28),
            children: [
              const PageHeader(title: '设置', subtitle: '外观、阅读器与 AI'),
              const SizedBox(height: 12),
              // ---------------------------------------------------------
              // 外观
              // ---------------------------------------------------------
              const AppearanceSection(),

              // ---------------------------------------------------------
              // 阅读器
              // ---------------------------------------------------------
              ReaderSection(draft: _draft),

              // =========================================================
              // AI 设置
              // =========================================================
              const SettingsGroupLabel('AI 设置'),

              // 服务与模型
              ServiceModelSection(
                draft: _draft,
                onApiKeyEdited: () {
                  _apiKeyReady.value = _draft.apiKey.text.trim().isNotEmpty;
                },
              ),

              // 翻译
              TranslateSection(draft: _draft),

              // 搜索
              SearchSection(draft: _draft),

              // 嵌入搜索
              EmbeddingSection(draft: _draft),

              // AI 回复
              AiReplySection(
                draft: _draft,
                loadTemplateText: _loadTemplateText,
              ),

              // Save AI config: only this block listens to the save gate,
              // so typing the key or entering 保存中… rebuilds just the button.
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 4),
                child: AnimatedBuilder(
                  animation: Listenable.merge([_apiKeyReady, _saving]),
                  builder: (context, _) {
                    final theme = Theme.of(context);
                    final canSave = !_saving.value && _apiKeyReady.value;
                    return Column(
                      children: [
                        FilledButton.icon(
                          onPressed: canSave ? _save : null,
                          icon: const Icon(LucideIcons.save, size: 20),
                          label: Text(
                            _saving.value ? '保存中…' : '保存 AI 配置',
                          ),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(44),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          canSave ? '修改后点击保存生效' : '填写 API Key 后可保存',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),

              // =========================================================
              // 对照阅读 (M7, plan §8)
              // =========================================================
              const SettingsGroupLabel('对照阅读'),
              const TranslationSettingsSection(),
            ],
          ),
        ),
      ),
    );
  }
}
