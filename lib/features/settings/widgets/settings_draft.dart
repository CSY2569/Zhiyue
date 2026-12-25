import 'package:flutter/material.dart';

import 'package:rbwa/src/rust/models/ai.dart';

/// The settings page's AI-config draft (FEATURES §6.1, §8.2).
///
/// Owned by the page State, not by the individual sections: the page's
/// ListView mounts sections lazily and disposes them once they scroll out
/// of the cache extent, so a section-local draft would lose unsaved edits
/// (and the save button must see every field, mounted or not). Sections are
/// independent [StatefulWidget]s that read and mutate this shared draft and
/// call their own setState -- a keystroke or slider drag rebuilds only the
/// section it happened in, while the draft itself survives section unmounts.
///
/// Hydration fills the draft once, when the persisted config first arrives
/// (the page triggers it outside build); later provider updates -- e.g. the
/// state write after a successful save -- never overwrite the user's draft.
class SettingsDraft {
  final baseUrl = TextEditingController();
  final apiKey = TextEditingController();
  final textModel = TextEditingController();
  final visionBaseUrl = TextEditingController();
  final visionApiKey = TextEditingController();
  final visionModel = TextEditingController();

  /// Target language for translation (one of the chips; default 中文).
  String targetLang = '中文';

  /// Extra target languages the user added.
  List<String> customLangs = [];
  final searchBaseUrl = TextEditingController();
  final searchApiKey = TextEditingController();
  bool webSearch = false;

  /// Search backend, exposed as a single two-way choice (设置 → 搜索):
  /// - 'builtin': server-side search over the Anthropic Messages protocol,
  ///   reusing the general Base URL / Key / model.
  /// - 'deepseek': the DeepSeek Tools API (Search, optional Fetch).
  String searchMode = 'builtin';

  /// Whether DeepSeek search fetches the leading pages' body text.
  bool searchFetchPages = false;

  /// Built-in search wire protocol, chosen by the user:
  /// - 'anthropic': Anthropic Messages `web_search` server tool (DeepSeek
  ///   executes hosted search only on this protocol).
  /// - 'responses': OpenAI-style Responses `web_search` tool (providers that
  ///   implement it, e.g. OpenAI; DeepSeek silently ignores the tool).
  String searchBuiltinProtocol = 'anthropic';

  /// Whether the general model accepts images (多模态); false -> a separate
  /// vision config is shown.
  bool supportsVision = false;

  /// Reserved embedding-search config (设置 → AI 设置 → 嵌入搜索).
  bool embeddingEnabled = false;
  final embeddingBaseUrl = TextEditingController();
  final embeddingApiKey = TextEditingController();
  final embeddingModel = TextEditingController();
  final vectorDbUrl = TextEditingController();
  final vectorDbApiKey = TextEditingController();
  final vectorDbCollection = TextEditingController();

  /// Text protocol: 'chat_completions' (default) or 'responses'.
  String apiProtocol = 'chat_completions';
  String ocrMode = 'high_precision';
  bool includeBookHistory = true;

  /// How many recent turns of thread history go into each request;
  /// 0 = no cap (the pre-existing behaviour).
  int historyWindow = 0;
  bool enableReasoning = false;
  String reasoningEffort = 'medium';
  double temperature = 0.7;
  String promptTemplate = 'general';
  final customPrompt = TextEditingController();
  final customPromptName = TextEditingController();
  final templateEdit = TextEditingController();
  List<CustomPrompt> savedTemplates = [];

  /// User edits of the built-in templates (template id -> text); persisted
  /// as template_overrides. The async-loaded defaults live in the other map.
  final Map<String, String> templateEdits = {};
  final Map<String, String> templateDefaults = {};

  /// Whether the persisted config has already been folded in (once).
  bool hydrated = false;

  /// Fill the draft from the persisted config once it arrives. Returns
  /// whether this call actually hydrated (the first non-null config wins).
  bool hydrate(AiConfig config) {
    if (hydrated) return false;
    hydrated = true;
    baseUrl.text = config.baseUrl;
    apiKey.text = config.apiKey;
    textModel.text = config.textModel;
    visionBaseUrl.text = config.visionBaseUrl ?? '';
    visionApiKey.text = config.visionApiKey ?? '';
    visionModel.text = config.visionModel;
    targetLang =
        config.translateTargetLang.isEmpty ? '中文' : config.translateTargetLang;
    customLangs = [...config.translateCustomLangs];
    supportsVision = config.modelSupportsVision;
    searchBaseUrl.text = config.searchBaseUrl ?? '';
    searchApiKey.text = config.searchApiKey ?? '';
    embeddingEnabled = config.embeddingEnabled;
    embeddingBaseUrl.text = config.embeddingBaseUrl ?? '';
    embeddingApiKey.text = config.embeddingApiKey ?? '';
    embeddingModel.text = config.embeddingModel;
    vectorDbUrl.text = config.vectorDbUrl ?? '';
    vectorDbApiKey.text = config.vectorDbApiKey ?? '';
    vectorDbCollection.text = config.vectorDbCollection;
    searchMode = (!config.searchUseBuiltin &&
            config.searchThirdPartyProtocol == 'deepseek')
        ? 'deepseek'
        : 'builtin';
    searchBuiltinProtocol =
        config.searchBuiltinProtocol == 'responses' ? 'responses' : 'anthropic';
    searchFetchPages = config.searchFetchPages > 0;
    apiProtocol =
        config.apiProtocol == 'responses' ? 'responses' : 'chat_completions';
    webSearch = config.webSearchEnabled;
    ocrMode = config.ocrMode == 'fast' ? 'fast' : 'high_precision';
    includeBookHistory = config.includeBookHistory;
    historyWindow = config.historyWindow < 0 ? 0 : config.historyWindow;
    enableReasoning = config.enableReasoning;
    reasoningEffort =
        const {'low', 'medium', 'high'}.contains(config.reasoningEffort)
            ? config.reasoningEffort
            : 'medium';
    temperature = config.temperature.clamp(0.0, 2.0);
    promptTemplate = config.promptTemplate;
    customPrompt.text = config.customPrompt;
    savedTemplates = [...config.customPrompts];
    templateEdits
      ..clear()
      ..addAll(config.templateOverrides);
    return true;
  }

  void dispose() {
    baseUrl.dispose();
    apiKey.dispose();
    textModel.dispose();
    visionBaseUrl.dispose();
    visionApiKey.dispose();
    visionModel.dispose();
    searchBaseUrl.dispose();
    searchApiKey.dispose();
    embeddingBaseUrl.dispose();
    embeddingApiKey.dispose();
    embeddingModel.dispose();
    vectorDbUrl.dispose();
    vectorDbApiKey.dispose();
    vectorDbCollection.dispose();
    customPrompt.dispose();
    customPromptName.dispose();
    templateEdit.dispose();
  }
}