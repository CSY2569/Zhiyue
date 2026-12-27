//! pdfium-backed PDF implementation (M2).
//!
//! Binds the native `libpdfium.so` (bundled in the app's `lib/` dir) via
//! `pdfium-render`, caches the `Pdfium` handle in a process-global `OnceLock`,
//! and holds the currently-open document behind a `Mutex`. Only one document
//! is open at a time (the reader is single-document).

use std::path::PathBuf;
use std::sync::{Mutex, OnceLock};

use pdfium_render::prelude::*;

use crate::error::{AppError, AppResult};
use crate::pdf::types::{CharBox, OutlineEntry, PageBitmap};

/// Cached singleton `Pdfium` handle (bound once per process).
static PDFIUM: OnceLock<Pdfium> = OnceLock::new();

/// Process-wide serialization for ALL pdfium calls.
///
/// pdfium is NOT safe for concurrent use, even across separate documents and
/// even with `pdfium-render`'s `thread_safe` feature (that only makes the Rust
/// wrapper `Send + Sync`; the C library still has shared global state). Calling
/// it from several threads at once makes text extraction silently return EMPTY
/// and rendering fail with `PdfiumLibraryInternalError`. Since bilingual
/// translation extracts/renders on background workers concurrently with the
/// reader's own renders, every pdfium entry point must take this lock.
static PDFIUM_LOCK: Mutex<()> = Mutex::new(());

/// The currently-open document. Only one PDF is open at a time.
static DOC: Mutex<Option<PdfDocument<'static>>> = Mutex::new(None);

/// The stored path of the currently-open document, for re-open detection.
static DOC_PATH: Mutex<Option<String>> = Mutex::new(None);

/// The translated pane's mono PDF, cached across page renders (C7): scrolling
/// the 对照 view used to re-open and re-parse the whole mono PDF per page.
/// One entry keyed by path (the pane shows one book at a time); a different
/// path replaces it. Independent of the reader's [DOC]. Invalidated whenever
/// the artifact is installed or cleared (the file at the same path changes).
static TRANS_DOC: Mutex<Option<(String, PdfDocument<'static>)>> = Mutex::new(None);

// The `PdfDocument` borrows from the `Pdfium` in `PDFIUM`, which lives for the
// process lifetime (OnceLock). The `thread_safe` feature makes the handles
// `Send + Sync`. We transmute the borrow to `'static` so it can be stored in
// the static `DOC`; this is sound because `PDFIUM` is never replaced/dropped.

/// Guards one-time library binding. `Pdfium::new()` panics if called twice
/// (`assert!(BINDINGS.get().is_none())`), so the check-then-act in [pdfium]
/// must itself be serialized -- concurrent first calls used to abort the
/// process with SIGTRAP.
static PDFIUM_INIT: Mutex<()> = Mutex::new(());

/// Android-only: the app's native library directory, supplied by the platform
/// layer (`context.applicationInfo.nativeLibraryDir`). `current_exe()` returns
/// the zygote's `app_process` on Android, so executable-relative probing cannot
/// work; `dlopen` usually resolves `libpdfium.so` from the app namespace, but
/// the explicit absolute path is the reliable fallback.
static NATIVE_LIB_DIR: OnceLock<PathBuf> = OnceLock::new();

/// Sets the native library directory used to locate `libpdfium.so` on Android.
/// Must be called before the first PDF render; later calls are ignored.
pub fn set_native_library_dir(dir: PathBuf) -> bool {
    NATIVE_LIB_DIR.set(dir).is_ok()
}

/// Returns the cached `Pdfium` handle, binding the native library on first call.
fn pdfium() -> AppResult<&'static Pdfium> {
    if let Some(h) = PDFIUM.get() {
        return Ok(h);
    }
    let _init_guard = PDFIUM_INIT.lock().unwrap_or_else(|e| e.into_inner());
    // Re-check after taking the init lock: another thread may have bound it.
    if let Some(h) = PDFIUM.get() {
        return Ok(h);
    }
    // Candidate locations for libpdfium.so, tried in order:
    //   0. Android: the app's native library dir (set by the platform layer)
    //   1. the executable's directory            (dev: .so next to the binary)
    //   2. the executable's `lib/` subdirectory  (bundled app: bundle/lib/)
    //   3. the working dir's `rust/libpdfium/`   (`flutter test` from the repo
    //      root: fetch_pdfium.sh places the lib there, flutter_tester's own
    //      dir does not contain it)
    //   4. the working directory
    //   5. a system-installed library            (e.g. distro package)
    let mut candidates: Vec<PathBuf> = Vec::new();
    #[cfg(target_os = "android")]
    if let Some(dir) = NATIVE_LIB_DIR.get() {
        candidates.push(dir.clone());
    }
    if let Some(dir) = exe_dir() {
        candidates.push(dir.clone());
        candidates.push(dir.join("lib"));
    }
    // Cargo test/dev: the crate root is `rust/`, so this finds the
    // `rust/libpdfium/libpdfium.so` that fetch_pdfium.sh installs. On a
    // packaged build the baked path simply does not exist and is skipped.
    candidates.push(PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("libpdfium"));
    if let Ok(cwd) = std::env::current_dir() {
        candidates.push(cwd.join("rust").join("libpdfium"));
        candidates.push(cwd);
    }

    let mut bindings = None;
    for dir in &candidates {
        if let Ok(b) = Pdfium::bind_to_library(Pdfium::pdfium_platform_library_name_at_path(dir)) {
            bindings = Some(b);
            break;
        }
    }
    let bindings = bindings
        .or_else(|| Pdfium::bind_to_system_library().ok())
        .ok_or_else(|| {
            AppError::Pdf("libpdfium not found: run scripts/fetch_pdfium.sh and rebuild".into())
        })?;
    let handle = Pdfium::new(bindings);
    let _ = PDFIUM.set(handle);
    Ok(PDFIUM.get().expect("pdfium just set"))
}

/// The shared handle for INDEPENDENT document opens (bilingual reading M7:
/// paragraph extraction / formula capture, plus thumbnails). Loading another
/// document through this handle never touches the reader's global [DOC]
/// lock, so background translation work cannot block page rendering.
pub fn shared_handle() -> AppResult<&'static Pdfium> {
    pdfium()
}

/// Resolves the directory containing the running executable (bundle `lib/`).
fn exe_dir() -> Option<PathBuf> {
    std::env::current_exe()
        .ok()
        .and_then(|p| p.parent().map(std::path::Path::to_path_buf))
}

/// Opens a PDF document and caches it as the active document.
/// Returns the page count. Re-opening the same path is a no-op.
pub fn open(path: &str) -> AppResult<i64> {
    let _pdfium_guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let pdfium = pdfium()?;

    // Skip re-opening if the same document is already active.
    let already = DOC_PATH.lock().unwrap().clone();
    if already.as_deref() == Some(path) {
        if let Some(doc) = DOC.lock().unwrap().as_ref() {
            return Ok(doc.pages().len() as i64);
        }
    }

    let doc = pdfium.load_pdf_from_file(path, None)?;
    let count = doc.pages().len() as i64;

    // SAFETY: the borrow from `pdfium` is 'static because `PDFIUM` never drops.
    let doc_static: PdfDocument<'static> = unsafe { std::mem::transmute(doc) };
    *DOC.lock().unwrap() = Some(doc_static);
    *DOC_PATH.lock().unwrap() = Some(path.to_string());

    Ok(count)
}

/// Ensures a document is open, running `f` against it.
///
/// Takes the process-wide pdfium lock (pdfium is not thread-safe), then the
/// document slot. Readers, thumbnails, text extraction and the bilingual
/// translation path all serialize through this one lock.
fn with_doc<F, R>(f: F) -> AppResult<R>
where
    F: FnOnce(&PdfDocument<'_>) -> AppResult<R>,
{
    let _pdfium_guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let guard = DOC.lock().unwrap_or_else(|e| e.into_inner());
    let doc = guard
        .as_ref()
        .ok_or_else(|| AppError::Pdf("no document open -- call open_book first".into()))?;
    f(doc)
}

/// Convert a rendered pdfium bitmap into the FFI-friendly struct, attaching
/// the page's true point dimensions (which the pixel cap never changes).
fn page_bitmap(bitmap: PdfBitmap<'_>, page_w: f64, page_h: f64) -> PageBitmap {
    PageBitmap {
        width: bitmap.width() as u32,
        height: bitmap.height() as u32,
        page_width: page_w,
        page_height: page_h,
        rgba: bitmap.as_rgba_bytes(),
    }
}

/// Per-character normalized boxes for one page. Shared by the open-document
/// and arbitrary-file paths so the coordinate transform (top-left origin,
/// [0,1], y flipped from PDF's bottom-left origin) has one implementation.
fn char_boxes(pg: &PdfPage<'_>, page_w: f32, page_h: f32) -> AppResult<Vec<CharBox>> {
    let text = pg.text()?;
    let mut out = Vec::new();
    for char in text.chars().iter() {
        let ch = char.unicode_string().unwrap_or_default();
        if ch.is_empty() {
            continue;
        }
        // tight_bounds -> PdfRect -> to_quad_points gives us left/bottom/
        // width/height accessors (PdfRect's own corners are private).
        if let Ok(rect) = char.tight_bounds() {
            let quad = rect.to_quad_points();
            let w = (quad.width().value / page_w).max(0.0);
            let h = (quad.height().value / page_h).max(0.0);
            out.push(CharBox {
                char: ch,
                x: (quad.left().value / page_w).max(0.0),
                // PDF's origin is bottom-left; Flutter's is top-left, so
                // flip y here. Selection/highlight layers then use the
                // boxes as-is (M3, FEATURES 4.1.2 / 4.3.4).
                y: (1.0 - (quad.bottom().value + quad.height().value) / page_h).clamp(0.0, 1.0),
                w,
                h,
            });
        }
    }
    Ok(out)
}

/// Upper bound on the pixels of ONE rendered page.
///
/// The reader can ask for zoom 4.0 × dpi 3.0, which on an A4 page would be
/// ~7.1k × 10k px = 285MB of RGBA -- enough to OOM a phone and to make every
/// texture upload a multi-frame stall. We keep the aspect ratio and shrink the
/// request past the cap instead; at that density the extra pixels are not
/// visible anyway (the viewport shows a fraction of the page).
#[cfg(target_os = "android")]
const MAX_PAGE_PIXELS: f64 = 12_000_000.0; // ~48MB RGBA
#[cfg(not(target_os = "android"))]
const MAX_PAGE_PIXELS: f64 = 40_000_000.0; // ~160MB RGBA (desktop headroom)

/// Scale factor that keeps `w × h` within [MAX_PAGE_PIXELS].
pub(crate) fn clamp_scale_for_pixels(page_w: f64, page_h: f64, scale: f64) -> f64 {
    if page_w <= 0.0 || page_h <= 0.0 || scale <= 0.0 {
        return scale;
    }
    let pixels = page_w * page_h * scale * scale;
    if pixels <= MAX_PAGE_PIXELS {
        return scale;
    }
    (MAX_PAGE_PIXELS / (page_w * page_h)).sqrt()
}

/// Renders `page` (0-indexed) at the given zoom factor (1.0 = 100%) to RGBA.
/// `dpi_scale` multiplies the pixel dimensions for high-DPI output.
pub fn render_page(page: i64, zoom: f32, dpi_scale: f32) -> AppResult<PageBitmap> {
    with_doc(|doc| {
        let pg = doc.pages().get(page as PdfPageIndex)?;

        let page_w = pg.width().value;
        let page_h = pg.height().value;
        let scale = clamp_scale_for_pixels(
            f64::from(page_w),
            f64::from(page_h),
            f64::from(zoom * dpi_scale),
        );
        let target_w = (f64::from(page_w) * scale).max(1.0) as i32;
        let target_h = (f64::from(page_h) * scale).max(1.0) as i32;

        // `as_rgba_bytes()` normalizes the pixel format to RGBA regardless of
        // the bitmap's internal format, so we use the default (BGRA).
        let config = PdfRenderConfig::new()
            .set_target_width(target_w)
            .set_target_height(target_h);

        let bitmap = pg.render_with_config(&config)?;

        Ok(page_bitmap(bitmap, f64::from(page_w), f64::from(page_h)))
    })
}

/// Generates a small thumbnail for the sidebar (FEATURES 3.4.1).
/// `max_size` is the longest edge in pixels.
pub fn thumbnail(page: i64, max_size: u32) -> AppResult<PageBitmap> {
    with_doc(|doc| {
        let pg = doc.pages().get(page as PdfPageIndex)?;
        let page_w = f64::from(pg.width().value);
        let page_h = f64::from(pg.height().value);

        let config = PdfRenderConfig::new().thumbnail(max_size as i32);

        let bitmap = pg.render_with_config(&config)?;

        Ok(page_bitmap(bitmap, page_w, page_h))
    })
}

/// Extracts text + per-character bounding boxes for a page (FEATURES 4.1.2).
/// Coordinates are normalized to [0,1] relative to page dimensions. M2
/// provides the data; M3 consumes it for selection.
pub fn extract_text(page: i64) -> AppResult<Vec<CharBox>> {
    with_doc(|doc| {
        let pg = doc.pages().get(page as PdfPageIndex)?;

        let page_w = pg.width().value.max(1.0);
        let page_h = pg.height().value.max(1.0);
        char_boxes(&pg, page_w, page_h)
    })
}

/// Renders page [page] (0-indexed) of [path] so the page is about
/// [target_width_px] pixels wide: the scale is derived from the page's own
/// point width, so callers never rasterize more pixels than they display.
/// Clamped to [0.5, 4.0]x to keep degenerate inputs sane.
pub fn render_page_file_to_width(
    path: &str,
    page: i64,
    target_width_px: i64,
) -> AppResult<PageBitmap> {
    let _guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let pdfium = pdfium()?;
    let doc = pdfium.load_pdf_from_file(path, None)?;
    render_doc_page_to_width(&doc, page, target_width_px)
}

/// The width-targeted render core, shared by the per-call and cached paths.
fn render_doc_page_to_width(
    doc: &PdfDocument<'_>,
    page: i64,
    target_width_px: i64,
) -> AppResult<PageBitmap> {
    let pg = doc.pages().get(page as PdfPageIndex)?;
    let page_w = pg.width().value;
    let page_h = pg.height().value;
    let scale = (target_width_px.max(64) as f32 / page_w.max(1.0)).clamp(0.5, 4.0);
    let config = PdfRenderConfig::new()
        .set_target_width((page_w * scale).max(1.0) as i32)
        .set_target_height((page_h * scale).max(1.0) as i32);
    let bitmap = pg.render_with_config(&config)?;
    Ok(page_bitmap(bitmap, f64::from(page_w), f64::from(page_h)))
}

/// Per-char boxes of one page of an ARBITRARY PDF file (the translated
/// book's mono PDF): same normalization as [extract_text] (top-left origin,
/// [0,1]). Selection on the translated pane reuses the original-pane
/// machinery against these boxes.
pub fn extract_text_file(path: &str, page: i64) -> AppResult<Vec<CharBox>> {
    with_document_file(path, |doc| {
        let pg = doc.pages().get(page as PdfPageIndex)?;
        let page_w = pg.width().value.max(1.0);
        let page_h = pg.height().value.max(1.0);
        char_boxes(&pg, page_w, page_h)
    })
}

/// Runs [f] against the cached translated-pane document, opening (and
/// caching) it only when the path changed. Caller-visible behavior matches
/// [with_document_file]; the handle is reused across pages instead of
/// re-parsing the mono PDF per render / selection.
fn with_translated_doc<F, R>(path: &str, f: F) -> AppResult<R>
where
    F: FnOnce(&PdfDocument<'_>) -> AppResult<R>,
{
    let _guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let pdfium = pdfium()?;
    let mut cached = TRANS_DOC.lock().unwrap_or_else(|e| e.into_inner());
    let matches = cached.as_ref().map(|(p, _)| p == path).unwrap_or(false);
    if !matches {
        let doc = pdfium.load_pdf_from_file(path, None)?;
        // SAFETY: same as [open] -- the borrow from `PDFIUM` is process-lifetime.
        let doc_static: PdfDocument<'static> = unsafe { std::mem::transmute(doc) };
        *cached = Some((path.to_string(), doc_static));
    }
    let (_, doc) = cached.as_ref().expect("just populated");
    f(doc)
}

/// Width-targeted render of the translated pane's mono PDF through the cached
/// handle (C7): scrolling reuses one parsed document instead of one open per
/// page.
pub fn render_translated_page_cached(
    path: &str,
    page: i64,
    target_width_px: i64,
) -> AppResult<PageBitmap> {
    with_translated_doc(path, |doc| render_doc_page_to_width(doc, page, target_width_px))
}

/// Per-char boxes of the translated pane's mono PDF through the cached handle
/// (selection on the translated pane).
pub fn extract_translated_text_cached(path: &str, page: i64) -> AppResult<Vec<CharBox>> {
    with_translated_doc(path, |doc| {
        let pg = doc.pages().get(page as PdfPageIndex)?;
        let page_w = pg.width().value.max(1.0);
        let page_h = pg.height().value.max(1.0);
        char_boxes(&pg, page_w, page_h)
    })
}

/// Drop the cached translated-pane document. Called whenever the artifact at
/// the cached path is replaced or deleted -- pdfium keeps parsed structure
/// from the OLD file, so a same-path overwrite must not reuse the handle.
pub fn close_translated_cache() {
    let _guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    // Dropping the PdfDocument calls pdfium -- under the lock, like [close].
    *TRANS_DOC.lock().unwrap_or_else(|e| e.into_inner()) = None;
}

/// Whether a page has extractable text (FEATURES 7.1.2: empty -> scanned).
pub fn page_has_text(page: i64) -> AppResult<bool> {
    with_doc(|doc| {
        let pg = doc.pages().get(page as PdfPageIndex)?;
        let text = pg.text()?;
        Ok(!text.is_empty() && !text.all().trim().is_empty())
    })
}

/// Document outline / table of contents (FEATURES 3.4.2).
/// Recursively walks bookmarks; each entry carries a 0-indexed page or -1.
pub fn outline() -> AppResult<Vec<OutlineEntry>> {
    with_doc(|doc| {
        let mut out = Vec::new();
        // Walk only the top-level sibling chain; bookmark_to_entry recurses
        // into each node's children. Do NOT use `bookmarks().iter()`: pdfium's
        // iterator is a depth-first walk over the whole tree, so every
        // descendant would also be pushed as a top-level entry -- duplicating
        // each section once at the top level and once under its parent.
        if let Some(root) = doc.bookmarks().root() {
            let mut current = root;
            let mut index = 0usize;
            loop {
                // Keys address nodes by their position in the DOCUMENT, which is
                // what the overrides table stores; the merged view may reorder
                // or hide nodes, so positions there are not stable.
                out.push(bookmark_to_entry(
                    &current,
                    crate::pdf::outline_edit::top_key(index),
                ));
                index += 1;
                match current.next_sibling() {
                    Some(sibling) => current = sibling,
                    None => break,
                }
            }
        }
        Ok(out)
    })
}

fn bookmark_to_entry(bm: &PdfBookmark<'_>, key: String) -> OutlineEntry {
    let title = bm.title().unwrap_or_default();
    let page = bm
        .destination()
        .and_then(|d| d.page_index().ok())
        .map(|i| i as i64)
        .unwrap_or(-1);
    let mut children = Vec::new();
    if let Some(child) = bm.first_child() {
        let mut sibling = child;
        let mut index = 0usize;
        loop {
            children.push(bookmark_to_entry(
                &sibling,
                crate::pdf::outline_edit::child_key(&key, index),
            ));
            index += 1;
            match sibling.next_sibling() {
                Some(next) => sibling = next,
                None => break,
            }
        }
    }
    OutlineEntry {
        key,
        title,
        page,
        children,
    }
}

/// Closes the active document, releasing its memory -- but only when it is
/// still the document the caller left. A reader-exit close can land AFTER the
/// next book's open (reader A -> reader B navigation), and must not tear down
/// the new document, so the stored path is the guard. Returns whether the
/// active document was actually closed.
pub fn close(expected_path: &str) -> bool {
    let _guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let mut path = DOC_PATH.lock().unwrap_or_else(|e| e.into_inner());
    if path.as_deref() != Some(expected_path) {
        return false;
    }
    *DOC.lock().unwrap_or_else(|e| e.into_inner()) = None;
    *path = None;
    true
}

/// Render page [page] of the PDF at [path] to a thumbnail through an
/// INDEPENDENT document ([extract_document_text] does the same for text), so
/// rebuilding a missing cover never disturbs the reader's open document.
pub fn render_thumbnail_file(path: &str, page: i64, max_size: u32) -> AppResult<PageBitmap> {
    let _guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let pdfium = pdfium()?;
    let doc = pdfium.load_pdf_from_file(path, None)?;
    let pg = doc.pages().get(page as PdfPageIndex)?;
    let page_w = f64::from(pg.width().value);
    let page_h = f64::from(pg.height().value);
    let config = PdfRenderConfig::new().thumbnail(max_size as i32);
    let bitmap = pg.render_with_config(&config)?;
    Ok(page_bitmap(bitmap, page_w, page_h))
}

/// Renders page [page] (0-indexed) of an arbitrary PDF FILE at [scale]x
/// (1.0 = 72 dpi) via an INDEPENDENT document handle -- used by the
/// translated-pane renderer to rasterize pages of the engine's mono PDF
/// without touching the reader's open document.
pub fn render_page_file(path: &str, page: i64, scale: f32) -> AppResult<PageBitmap> {
    let _guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let pdfium = pdfium()?;
    let doc = pdfium.load_pdf_from_file(path, None)?;
    let pg = doc.pages().get(page as PdfPageIndex)?;
    let page_w = pg.width().value;
    let page_h = pg.height().value;
    let scale = scale.max(0.1);
    let config = PdfRenderConfig::new()
        .set_target_width((page_w * scale).max(1.0) as i32)
        .set_target_height((page_h * scale).max(1.0) as i32);
    let bitmap = pg.render_with_config(&config)?;
    Ok(page_bitmap(bitmap, f64::from(page_w), f64::from(page_h)))
}

/// Plain text of every page of [path] via an INDEPENDENT document (M6: the
/// search-index builder uses this so it never touches the reader's open
/// document -- pdfium keeps one global document and swapping it would
/// corrupt what the reader renders). Each page's text is the per-character
/// unicode strings concatenated -- exactly what the char-box layer builds,
/// so hit highlighting offsets align with CharBox indices.
pub fn extract_document_text(path: &str) -> AppResult<Vec<String>> {
    // Open + page count under one lock, then ONE LOCK PER PAGE. Holding the
    // global lock across the whole book froze the reader's renders for the
    // seconds a large document takes to extract (search index build); now
    // render requests interleave between pages.
    let (doc, count) = {
        let _guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
        let pdfium = pdfium()?;
        let doc = pdfium.load_pdf_from_file(path, None)?;
        let count = doc.pages().len();
        (doc, count)
    };
    let mut out = Vec::with_capacity(count as usize);
    for i in 0..count {
        let _guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
        let page = doc.pages().get(i as PdfPageIndex)?;
        let text = page.text()?;
        let s: String = text
            .chars()
            .iter()
            .map(|c| c.unicode_string().unwrap_or_default())
            .collect();
        out.push(s);
    }
    Ok(out)
}

/// Runs [f] against an INDEPENDENT document opened from [path] while holding
/// the process-wide pdfium lock. This is the supported way for the bilingual
/// translation path to read a book without touching the reader's open
/// document, and without racing concurrent pdfium calls (which silently
/// corrupt text extraction).
pub fn with_document_file<F, R>(path: &str, f: F) -> AppResult<R>
where
    F: FnOnce(&PdfDocument<'_>) -> AppResult<R>,
{
    let _guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let pdfium = pdfium()?;
    let doc = pdfium.load_pdf_from_file(path, None)?;
    f(&doc)
}

/// Opens an INDEPENDENT document ONCE for a multi-page batch job (the
/// translation extractor): the handle is reused across pages instead of
/// re-parsing the whole file per page (a 500-page book paid 1000+ full
/// opens). Each subsequent pdfium call still takes PDFIUM_LOCK individually
/// (e.g. via [with_pdfium_lock]), so the reader's renders interleave between
/// pages -- holding the handle is NOT holding the lock.
pub fn open_independent(path: &str) -> AppResult<PdfDocument<'static>> {
    let _guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let pdfium = pdfium()?;
    let doc = pdfium.load_pdf_from_file(path, None)?;
    // SAFETY: same as [open] -- the borrow from `PDFIUM` is process-lifetime
    // (OnceLock, never replaced/dropped), so the handle may outlive this call.
    Ok(unsafe { std::mem::transmute(doc) })
}

/// Serializes an arbitrary pdfium operation under the process-wide lock. The
/// translation writer uses this to create/save/render PDFs safely.
pub fn with_pdfium_lock<F, R>(f: F) -> AppResult<R>
where
    F: FnOnce(&'static Pdfium) -> AppResult<R>,
{
    let _guard = PDFIUM_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let pdfium = pdfium()?;
    f(pdfium)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Regression: concurrent pdfium use must not corrupt results. Before the
    /// `PDFIUM_LOCK` was added, three threads extracting at once silently got
    /// ZERO results (pdfium is not thread-safe), which made the bilingual
    /// translator cache empty pages and never call the API.
    ///
    /// Skips when libpdfium is unreachable (run from the repo root).
    /// Benchmark (ignored): raster cost of the translated pane's old fixed
    /// 3.0-dpi render vs the new display-width render, on a real translated
    /// PDF given via `RBWA_BENCH_PDF`.
    ///
    /// ```text
    /// RBWA_BENCH_PDF=/path/translated.pdf cargo test --all-features -- \
    ///   --ignored render_width_benchmark --nocapture
    /// ```
    #[test]
    #[ignore = "manual benchmark"]
    fn render_width_benchmark() {
        use std::time::Instant;
        let Ok(pdf) = std::env::var("RBWA_BENCH_PDF") else {
            eprintln!("set RBWA_BENCH_PDF");
            return;
        };
        type RenderCase<'a> = Box<dyn Fn() -> AppResult<PageBitmap> + 'a>;
        let cases: Vec<(&str, RenderCase<'_>)> = vec![
            (
                "fixed dpi 3.0 (old)",
                Box::new(|| render_page_file(&pdf, 2, 3.0)),
            ),
            (
                "target 768px (new, narrow pane)",
                Box::new(|| render_page_file_to_width(&pdf, 2, 768)),
            ),
            (
                "target 1280px (new, hi-dpi pane)",
                Box::new(|| render_page_file_to_width(&pdf, 2, 1280)),
            ),
        ];
        for (label, run) in cases {
            // warm
            let _ = run();
            let t = Instant::now();
            let bmp = run().expect("render");
            let ms = t.elapsed().as_millis();
            println!(
                "{label}: {}x{} = {:.2}MP in {ms}ms",
                bmp.width,
                bmp.height,
                (bmp.width as f64 * bmp.height as f64) / 1e6
            );
        }
    }

    /// Manual diagnostic: dump `extract_text_file` boxes for a PDF page so
    /// they can be compared against the rendered glyphs (alignment debugging).
    ///
    /// ```text
    /// RBWA_BOX_DUMP_PDF=/path/in.pdf RBWA_BOX_DUMP_PAGE=2 cargo test \
    ///   --all-features -- --ignored dump_text_boxes --nocapture
    /// ```
    #[test]
    #[ignore = "manual alignment diagnostic"]
    fn dump_text_boxes() {
        let pdf = std::env::var("RBWA_BOX_DUMP_PDF").expect("RBWA_BOX_DUMP_PDF");
        let page: i64 = std::env::var("RBWA_BOX_DUMP_PAGE")
            .ok()
            .and_then(|v| v.parse().ok())
            .unwrap_or(0);
        let boxes = extract_text_file(&pdf, page).expect("extract");
        println!("boxes={}", boxes.len());
        for b in boxes.iter() {
            println!(
                "{:?}\t{:.5}\t{:.5}\t{:.5}\t{:.5}",
                b.char, b.x, b.y, b.w, b.h
            );
        }
    }

    /// extract_text_file: normalized boxes of an arbitrary PDF file (the
    /// translated pane's selection data source). Skips without libpdfium.
    #[test]
    fn extract_text_file_returns_normalized_boxes() {
        let Ok(_) = pdfium() else {
            eprintln!("skipping: libpdfium not on the search path");
            return;
        };
        let path = std::env::temp_dir().join(format!("rbwa_etf_{}.pdf", std::process::id()));
        with_pdfium_lock(|p| {
            let mut doc = p.create_new_pdf()?;
            let font = doc.fonts_mut().helvetica();
            let mut page = doc.pages_mut().create_page_at_end(PdfPagePaperSize::a4())?;
            page.objects_mut().create_text_object(
                PdfPoints::new(60.0),
                PdfPoints::new(700.0),
                "Hello translated",
                font,
                PdfPoints::new(12.0),
            )?;
            doc.save_to_file(&path)?;
            Ok(())
        })
        .expect("build pdf");

        let boxes = extract_text_file(path.to_str().unwrap(), 0).expect("extract");
        assert!(!boxes.is_empty());
        let text: String = boxes.iter().map(|b| b.char.clone()).collect();
        assert!(text.contains("Hello"), "text: {text}");
        for b in &boxes {
            assert!((0.0..=1.0).contains(&b.x) && (0.0..=1.0).contains(&b.y));
            assert!(b.w > 0.0 && b.h > 0.0);
        }
        // The text sits in the upper half: y (top-left origin) < 0.5.
        let avg_y = boxes.iter().map(|b| b.y as f64).sum::<f64>() / boxes.len() as f64;
        assert!(avg_y < 0.5, "avg_y {avg_y}");

        let _ = std::fs::remove_file(&path);
    }

    #[test]
    fn concurrent_text_extraction_is_correct() {
        let Ok(_) = pdfium() else {
            eprintln!("skipping: libpdfium not on the search path");
            return;
        };
        // Build a small PDF on disk, then extract from several threads.
        let path = std::env::temp_dir().join(format!("rbwa_conc_{}.pdf", std::process::id()));
        {
            with_pdfium_lock(|p| {
                let mut d = p.create_new_pdf()?;
                let font = d.fonts_mut().helvetica();
                let mut page = d.pages_mut().create_page_at_end(PdfPagePaperSize::a4())?;
                let objects = page.objects_mut();
                objects.create_text_object(
                    PdfPoints::new(60.0),
                    PdfPoints::new(700.0),
                    "Concurrent extraction test line",
                    font,
                    PdfPoints::new(12.0),
                )?;
                d.save_to_file(&path)?;
                Ok(())
            })
            .expect("build pdf");
        }

        let mut handles = Vec::new();
        for _ in 0..3 {
            let p = path.clone();
            handles.push(std::thread::spawn(move || {
                with_document_file(p.to_str().unwrap(), |doc| {
                    let text = doc.pages().get(0)?.text()?.all();
                    Ok(text)
                })
            }));
        }
        for h in handles {
            let text = h.join().expect("thread panicked").expect("extract failed");
            assert!(
                text.contains("Concurrent extraction"),
                "concurrent extraction returned wrong/empty text: {text:?}"
            );
        }
        let _ = std::fs::remove_file(&path);
    }
}

#[cfg(test)]
mod pixel_cap_tests {
    use super::*;

    #[test]
    fn leaves_pixel_light_renders_unchanged() {
        // A4 at 1.5x * dpi 2 = 1.8k x 2.5k ≈ 4.5MP, well under the cap.
        let s = clamp_scale_for_pixels(595.0, 842.0, 3.0);
        assert!((s - 3.0).abs() < 1e-9);
    }

    #[test]
    fn caps_an_oversized_request_and_keeps_aspect() {
        let scale = clamp_scale_for_pixels(595.0, 842.0, 12.0); // 4x * dpi 3
        assert!(scale < 12.0);
        let pixels = 595.0 * 842.0 * scale * scale;
        assert!(pixels <= MAX_PAGE_PIXELS + 1.0);
        // Aspect ratio is untouched because both dimensions share one scale.
        let ratio = (595.0 * scale) / (842.0 * scale);
        assert!((ratio - 595.0 / 842.0).abs() < 1e-9);
    }

    #[test]
    fn degenerate_input_is_passed_through() {
        assert_eq!(clamp_scale_for_pixels(0.0, 842.0, 2.0), 2.0);
        assert_eq!(clamp_scale_for_pixels(595.0, 842.0, 0.0), 0.0);
    }
}
