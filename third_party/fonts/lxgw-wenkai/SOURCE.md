# LXGW WenKai Screen

- Upstream project: <https://github.com/lxgw/LxgwWenKai-Screen>
- Typeface: LXGW WenKai Screen (霞鹜文楷屏幕阅读版), Regular (single weight)
- Source package: npm `lxgw-wenkai-subset@1.235.2`
  (`https://registry.npmjs.org/lxgw-wenkai-subset/-/lxgw-wenkai-subset-1.235.2.tgz`)
- Source file: `ttf/lxgwwenkaiscreen.original.v1.235.ttf`
  - SHA-256: `ebc6b86f893f033a9eb8988083ed8fcf2e7fa2739d062d42cb827299bbcecb20`
  - Stored here as `LXGWWenKaiScreen-Regular.ttf`
- License: SIL Open Font License 1.1 (`OFL.txt` in this directory; the
  distributed subset also ships `assets/fonts/ZhiYueKai-OFL.txt`).

The bundled `assets/fonts/ZhiYueKai-Regular.ttf` is generated from this source
by `scripts/subset_ui_font.sh` using the project's GB2312 + ASCII + general
punctuation + Latin-1 charset. Regenerate with:

```bash
PYTHONPATH=/path/to/fontTools python3 scripts/subset_ui_font.sh
```
