//! SQLite schema definition for RBWA.
//!
//! Implements the 10 data structures listed in `docs/FEATURES.md` §9.1:
//!   books, reading_progress, annotations, page_ocr_cache,
//!   page_text_index, ai_history, settings, categories, image_annotations.
//!
//! Conventions (per FEATURES §9.2.1):
//!   - WAL journal mode, foreign keys ON, cascade cleanup.
//!   - Normalized coordinates stored as REAL in [0.0, 1.0].
//!   - Timestamps as ISO-8601 TEXT (chrono).
//!
//! This module only *defines* SQL strings; [`crate::db::connection`] executes
//! them and manages the schema version table.

/// Schema version; bump on any breaking migration. Stored in `schema_version`.
///
/// 4: `ai_messages.image_path` -- vision screenshots persist for history
/// reload (FEATURES 6.6.2: 区域识图截图在历史对话中保留).
/// 5: full-text search (M6) -- `page_text_index.original_text` (snippet /
/// hit-locate source; `raw_text` holds the jieba-segmented text) and the
/// external-content FTS triggers that keep `page_text_fts` in sync.
/// 6: `ai_messages.action_type` -- per-message action label (翻译/解释/搜索/
/// 聊天/识图) so the history view can show which instruction produced each
/// turn, not just the thread's latest action.
/// 7: bilingual reading (M7) -- `translation_glossary` (fixed term pairs
/// for consistent naming); the per-page `page_translation_cache` added by
/// the same version was dropped again in v8.
/// 8: retire the built-in translation pipeline (replaced by the downloadable
/// external engine) -- `page_translation_cache` DROPPED, its rows have no
/// consumer; `translation_glossary` stays.
/// 9: `annotations.source` -- tag each text annotation with the pane it was
/// made on ('original' | 'translated').
/// 10: Android text-level translation -- `page_text_translation` caches one
/// row per (book, page, block, target language) so the mobile bilingual view
/// never pays twice for the same paragraph.
/// 11: `books.content_hash` -- de-duplicate imports by FILE CONTENT, not just
/// by original path. The same document reaches the app through several paths
/// (file picker vs. a shared copy in the cache dir), so path-only de-dup let
/// an identical book appear twice.
/// 12: `book_outline_overrides` -- user edits of a document's outline
/// (rename / hide / reorder) plus bookmarks added by the user. pdfium can only
/// READ an outline, so the edits live here and are merged over the original
/// tree at read time; the PDF itself is never rewritten.
/// 13: `reading_progress.zoom_basis` -- `zoom` becomes a physical-percentage
/// factor; legacy rows keep basis 1 and are converted on their first read.
pub const SCHEMA_VERSION: u32 = 13;

/// Indexes for per-book AI conversation windows (v3, FEATURES 6.5.4).
///
/// Created by [`crate::db::connection::migrate`] (idempotent), NOT from
/// `SCHEMA_SQL`: on a v2 database the `book_id` column only exists after the
/// ALTER in the migration chain, and `execute_batch(SCHEMA_SQL)` runs before
/// it -- an index referencing a missing column would fail init. The unique
/// partial index enforces one window per book at the DB level (null book_id =
/// the no-book window, unlimited).
/// Index for content-hash de-duplication (v11).
///
/// Like the AI window indexes this cannot live in `SCHEMA_SQL`: on a v10
/// database the `content_hash` column only exists after the ALTER in the
/// migration chain, and `execute_batch(SCHEMA_SQL)` runs before it.
pub fn ensure_book_hash_index(conn: &rusqlite::Connection) -> rusqlite::Result<()> {
    conn.execute_batch(
        "CREATE INDEX IF NOT EXISTS idx_books_content_hash ON books(content_hash);",
    )
}

/// Unique (partial) index over the content hash (v11).
///
/// Created only AFTER the startup duplicate cleanup has run: the index turns
/// "same content imported twice" from a bug into a database error. Partial
/// (`WHERE content_hash IS NOT NULL`) because legacy rows whose file was lost
/// keep a NULL hash and any number of them are legitimate.
pub fn ensure_book_hash_unique_index(conn: &rusqlite::Connection) -> rusqlite::Result<()> {
    conn.execute_batch(
        "CREATE UNIQUE INDEX IF NOT EXISTS uq_books_content_hash \
         ON books(content_hash) WHERE content_hash IS NOT NULL AND content_hash != '';",
    )
}

pub fn ensure_ai_window_indexes(conn: &rusqlite::Connection) -> rusqlite::Result<()> {
    conn.execute_batch(
        "CREATE INDEX IF NOT EXISTS idx_ai_threads_book ON ai_threads(book_id);
         CREATE UNIQUE INDEX IF NOT EXISTS uq_ai_threads_book
             ON ai_threads(book_id) WHERE book_id IS NOT NULL;",
    )
}

/// All CREATE statements, in dependency order (referenced tables first).
///
/// `IF NOT EXISTS` keeps this idempotent across reruns.
pub const SCHEMA_SQL: &str = r#"
-- ===========================================================================
-- 1. categories  (FEATURES 9.1.9)
--    Custom book classifications. books.category_id -> categories.id.
-- ===========================================================================
CREATE TABLE IF NOT EXISTS categories (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    name        TEXT NOT NULL UNIQUE,
    sort_order  INTEGER NOT NULL DEFAULT 0,
    created_at  TEXT NOT NULL DEFAULT (datetime('now'))
);

-- ===========================================================================
-- 2. books  (FEATURES 9.1.1)
--    Library entry. title / path / type / cover / pages / favorite /
--    category / last_opened. Duplicated by original path (de-dup on import).
-- ===========================================================================
CREATE TABLE IF NOT EXISTS books (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    title         TEXT NOT NULL,
    original_path TEXT NOT NULL UNIQUE,        -- de-dup key (FEATURES 2.1)
    stored_path   TEXT NOT NULL,               -- copy under app data dir
    file_type     TEXT NOT NULL,               -- 'pdf' | 'image'
    page_count    INTEGER NOT NULL DEFAULT 0,
    cover_path    TEXT,                        -- thumbnail path, nullable
    favorite      INTEGER NOT NULL DEFAULT 0,  -- 0/1 boolean
    category_id   INTEGER,
    last_opened_at TEXT,                       -- ISO-8601, nullable until first open
    imported_at   TEXT NOT NULL DEFAULT (datetime('now')),
    content_hash  TEXT,                        -- SHA-256 of the file (v11, de-dup)
    FOREIGN KEY (category_id) REFERENCES categories(id)
        ON DELETE SET NULL                     -- deleting a category unclassifies books
);
CREATE INDEX IF NOT EXISTS idx_books_last_opened ON books(last_opened_at DESC);
CREATE INDEX IF NOT EXISTS idx_books_category    ON books(category_id);
CREATE INDEX IF NOT EXISTS idx_books_file_type   ON books(file_type);

-- ===========================================================================
-- 3. reading_progress  (FEATURES 9.1.2 / 3.3.4)
--    Page number + zoom per book. Cascades on book delete.
-- ===========================================================================
CREATE TABLE IF NOT EXISTS reading_progress (
    book_id     INTEGER PRIMARY KEY,
    page        INTEGER NOT NULL DEFAULT 1,
    zoom        REAL NOT NULL DEFAULT 1.0,      -- 100% = actual printed size
    view_mode   TEXT NOT NULL DEFAULT 'single', -- 'single' | 'double_scroll' | 'double_page'
    zoom_basis  INTEGER NOT NULL DEFAULT 2,     -- 1 = legacy, 2 = physical
    updated_at  TEXT NOT NULL DEFAULT (datetime('now')),
    FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
);

-- ===========================================================================
-- 4. annotations  (FEATURES 9.1.3 / §4 text-layer marks)
--    Text-layer annotations: highlight / underline / strikethrough / note.
--    Coordinates normalized per page (FEATURES 4.3.4).
-- ===========================================================================
CREATE TABLE IF NOT EXISTS annotations (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    book_id     INTEGER NOT NULL,
    page        INTEGER NOT NULL,
    kind        TEXT NOT NULL,                 -- 'highlight'|'underline'|'strikethrough'|'note'
    source      TEXT NOT NULL DEFAULT 'original', -- 'original' | 'translated' pane (v9)
    text        TEXT,                          -- selected text the mark was created from
    content     TEXT,                          -- note text (nullable for mark-only)
    rects       TEXT NOT NULL,                 -- JSON array of normalized rects [{x,y,w,h}, ...]
    color       TEXT,                          -- hex color string
    created_at  TEXT NOT NULL DEFAULT (datetime('now')),
    updated_at  TEXT NOT NULL DEFAULT (datetime('now')),
    FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_annotations_book_page ON annotations(book_id, page);

-- ===========================================================================
-- 5. image_annotations  (FEATURES 9.1.10 / §5 image-layer marks)
--    Image-layer marks: brush / shape / sticky / stamp. Stored SEPARATELY
--    from text annotations, decoupled from OCR (FEATURES 5.5).
-- ===========================================================================
CREATE TABLE IF NOT EXISTS image_annotations (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    book_id     INTEGER NOT NULL,
    page        INTEGER NOT NULL,
    kind        TEXT NOT NULL,                 -- 'brush'|'shape'|'sticky'|'stamp'
    -- Normalized position + transform (FEATURES 5.5: type / normalized pos / style)
    x           REAL NOT NULL,                 -- normalized center x
    y           REAL NOT NULL,                 -- normalized center y
    w           REAL,                          -- normalized width (nullable for freehand)
    h           REAL,                          -- normalized height (nullable for freehand)
    rotation    REAL NOT NULL DEFAULT 0.0,
    -- Kind-specific payload as JSON: path points for brush, text for sticky,
    -- image bytes ref for stamp, geometry for shape.
    payload     TEXT NOT NULL,                 -- JSON
    style       TEXT NOT NULL,                 -- JSON: color / strokeWidth / fill / fontSize
    created_at  TEXT NOT NULL DEFAULT (datetime('now')),
    FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_image_ann_book_page ON image_annotations(book_id, page);

-- ===========================================================================
-- 6. page_ocr_cache  (FEATURES 9.1.5 / 7.1.4)
--    Full-page OCR result cache, keyed by (book_id, page). Cascades on book delete.
-- ===========================================================================
CREATE TABLE IF NOT EXISTS page_ocr_cache (
    book_id      INTEGER NOT NULL,
    page         INTEGER NOT NULL,
    ocr_mode     TEXT NOT NULL,                -- 'high_precision' | 'fast'
    result_json  TEXT NOT NULL,                -- serialized OcrResult (lines + rects + confidence)
    created_at   TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (book_id, page, ocr_mode),
    FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
);

-- ===========================================================================
-- 8. Full-text search (M6, FEATURES 3.5) -------------------------------
--    Per-page text: PDF pages use the native text layer, OCR-scanned pages
--    use the recognition result. `raw_text` is the JIEBA-SEGMENTED text the
--    FTS table indexes (unicode61 tokenizes space-separated CJK tokens);
--    `original_text` keeps the raw page text for snippets + hit location.
--    page_text_fts is an external-content table: the triggers below keep it
--    in sync, so the books-row FK cascade also removes FTS entries.
-- ===========================================================================
CREATE TABLE IF NOT EXISTS page_text_index (
    book_id   INTEGER NOT NULL,
    page      INTEGER NOT NULL,
    source    TEXT NOT NULL,                   -- 'pdf' | 'ocr'
    raw_text  TEXT NOT NULL,                   -- jieba-segmented (indexed)
    original_text TEXT,                        -- raw page text (snippet / locate)
    indexed_at TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (book_id, page),
    FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
);

-- FTS5 full-text index over page_text_index.raw_text. External content:
-- the FTS table stores only rowid + segmented text; queries JOIN back to
-- page_text_index for book_id / page / original_text.
CREATE VIRTUAL TABLE IF NOT EXISTS page_text_fts USING fts5(
    raw_text,
    content='page_text_index',
    content_rowid='rowid',
    tokenize='unicode61'
);

CREATE TRIGGER IF NOT EXISTS page_text_index_ai AFTER INSERT ON page_text_index BEGIN
    INSERT INTO page_text_fts(rowid, raw_text) VALUES (new.rowid, new.raw_text);
END;
CREATE TRIGGER IF NOT EXISTS page_text_index_ad AFTER DELETE ON page_text_index BEGIN
    INSERT INTO page_text_fts(page_text_fts, rowid, raw_text)
        VALUES ('delete', old.rowid, old.raw_text);
END;
CREATE TRIGGER IF NOT EXISTS page_text_index_au AFTER UPDATE OF raw_text ON page_text_index BEGIN
    INSERT INTO page_text_fts(page_text_fts, rowid, raw_text)
        VALUES ('delete', old.rowid, old.raw_text);
    INSERT INTO page_text_fts(rowid, raw_text) VALUES (new.rowid, new.raw_text);
END;

-- ===========================================================================
-- 9. ai_history  (FEATURES 9.1.7 / 6.5.4)
--    Persisted AI conversation windows + messages. One window per book:
--    every AI exchange inside a book shares its window (book_id); null
--    book_id = the no-book window. No FK to books -- deleting a book keeps
--    its conversation (per-window deletion is a user choice in the AI panel).
-- ===========================================================================
CREATE TABLE IF NOT EXISTS ai_threads (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    title       TEXT NOT NULL,                 -- book title snapshot / "未打开书籍"
    action_type TEXT NOT NULL,                 -- 'translate'|'explain'|'search'|'chat'|'vision' (latest action)
    book_id     INTEGER,                       -- owning book; null = no-book window
    created_at  TEXT NOT NULL DEFAULT (datetime('now')),
    updated_at  TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX IF NOT EXISTS idx_ai_threads_updated ON ai_threads(updated_at DESC);

CREATE TABLE IF NOT EXISTS ai_messages (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    thread_id   INTEGER NOT NULL,
    role        TEXT NOT NULL,                 -- 'user' | 'assistant' | 'system'
    content     TEXT NOT NULL,                 -- markdown
    image_path  TEXT,                          -- vision screenshot file (v4)
    action_type TEXT,                          -- per-message action label (v6)
    created_at  TEXT NOT NULL DEFAULT (datetime('now')),
    FOREIGN KEY (thread_id) REFERENCES ai_threads(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS ai_messages_thread ON ai_messages(thread_id, created_at);

-- ===========================================================================
-- 6b. Bilingual reading (M7)
--     Fixed term pairs for consistent naming across a whole book (plan §4.4).
--     `source_lang`/`target_lang` are optional DeepL-style language-pair
--     restrictions; null = the entry applies to every translation.
--     (The per-page `page_translation_cache` of the retired built-in
--     pipeline is gone -- v8 drops it; translation moved to an external
--     engine, whose artifacts live under `translated/{book_id}/` on disk.)
-- ===========================================================================
CREATE TABLE IF NOT EXISTS translation_glossary (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    source_term TEXT NOT NULL,
    target_term TEXT NOT NULL,
    source_lang TEXT,
    target_lang TEXT,
    created_at  TEXT NOT NULL DEFAULT (datetime('now'))
);

-- ===========================================================================
-- 6c. Text-level translation cache (Android v1, schema v10)
--     One row per translated block. The RetainPDF engine keeps its caches on
--     disk under retain_output/; this table is the mobile path's equivalent,
--     keyed by target language and model so switching either invalidates
--     cleanly. `source_hash` catches edited OCR text; `status` records
--     skipped blocks (formulas) so they are not re-sent.
-- ===========================================================================
CREATE TABLE IF NOT EXISTS page_text_translation (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    book_id         INTEGER NOT NULL,
    page            INTEGER NOT NULL,
    block_index     INTEGER NOT NULL,
    target_lang     TEXT NOT NULL,
    model           TEXT NOT NULL,
    source_hash     TEXT NOT NULL,
    kind            TEXT NOT NULL,
    sub_type        TEXT NOT NULL,
    x               REAL NOT NULL,
    y               REAL NOT NULL,
    w               REAL NOT NULL,
    h               REAL NOT NULL,
    source_text     TEXT NOT NULL,
    translated_text TEXT NOT NULL,
    status          TEXT NOT NULL,                -- 'done' | 'skipped' | 'failed'
    updated_at      TEXT NOT NULL DEFAULT (datetime('now')),
    UNIQUE(book_id, page, block_index, target_lang),
    FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_page_text_translation_lookup
    ON page_text_translation(book_id, page, target_lang);

-- ===========================================================================
-- 10. settings  (FEATURES 9.1.8 / §6.1, §8.2)
--     Key-value config store. API keys live ONLY here, never logged (§9.2.2).
-- ===========================================================================
CREATE TABLE IF NOT EXISTS settings (
    key         TEXT PRIMARY KEY,
    value       TEXT NOT NULL,                 -- JSON-encoded value
    updated_at  TEXT NOT NULL DEFAULT (datetime('now'))
);

-- ===========================================================================
-- 11. book_outline_overrides  (FEATURES 3.4.2, v12)
--     User edits of a document outline: rename, hide, reorder, and bookmarks
--     the user adds. pdfium has no outline write API, so edits are stored here
--     and merged over the original tree when the outline is read. The PDF file
--     is never modified -- it may be shared or exported as-is.
-- ===========================================================================
CREATE TABLE IF NOT EXISTS book_outline_overrides (
    book_id     INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    -- 'pdf:0.1.2' addresses a node by its sibling-index path in the document
    -- outline; 'bm:<n>' is an entry the user created.
    entry_key   TEXT    NOT NULL,
    parent_key  TEXT,                          -- NULL = top level
    title       TEXT,                          -- NULL = keep the document's title
    page        INTEGER,                       -- 0-indexed; -1 = no page target
    order_index INTEGER,                       -- NULL = keep document order
    hidden      INTEGER NOT NULL DEFAULT 0,
    updated_at  TEXT    NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (book_id, entry_key)
);

CREATE INDEX IF NOT EXISTS idx_outline_overrides_book
    ON book_outline_overrides(book_id);

-- ===========================================================================
-- schema_version: migration gate. Checked on every init_core().
-- ===========================================================================
CREATE TABLE IF NOT EXISTS schema_version (
    version    INTEGER PRIMARY KEY,
    applied_at TEXT NOT NULL DEFAULT (datetime('now'))
);
"#;

/// PRAGMAs applied right after opening a connection (FEATURES 9.2.1).
pub const PRAGMAS: &[&str] = &[
    "PRAGMA journal_mode = WAL;",
    "PRAGMA foreign_keys = ON;",
    "PRAGMA synchronous = NORMAL;",
];
