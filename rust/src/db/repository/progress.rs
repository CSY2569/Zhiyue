//! `reading_progress` table repository (FEATURES 9.1.2 / 3.3.4, M2).
//!
//! One row per book (`book_id` is the primary key). The row is upserted on
//! save; reading progress is cascade-deleted when a book is removed (FK).

use rusqlite::{params, Connection, OptionalExtension, Row};

use crate::error::{AppError, AppResult};
use crate::models::progress::{ReadingProgress, ViewMode};

fn row_to_progress(row: &Row) -> rusqlite::Result<ReadingProgress> {
    let view_mode_str: String = row.get(3)?;
    Ok(ReadingProgress {
        book_id: row.get(0)?,
        page: row.get(1)?,
        zoom: row.get(2)?,
        view_mode: ViewMode::from_db_str(&view_mode_str).unwrap_or(ViewMode::Single),
        updated_at: row.get(4)?,
    })
}

/// Load the saved reading position for a book. Returns `None` if no progress
/// has been saved yet (first open).
pub fn get(conn: &Connection, book_id: i64) -> AppResult<Option<ReadingProgress>> {
    let mut stmt = conn.prepare(
        "SELECT book_id, page, zoom, view_mode, updated_at \
         FROM reading_progress WHERE book_id = ?1",
    )?;
    let mut rows = stmt.query_map(params![book_id], row_to_progress)?;
    match rows.next() {
        Some(row) => Ok(Some(row?)),
        None => Ok(None),
    }
}

/// Last-read page for EVERY book with saved progress, in one query.
///
/// The library shelf shows "已读 N / M 页" on each card; asking per book would
/// be N round-trips through the FFI for a screenful of cards.
pub fn list_last_pages(conn: &Connection) -> AppResult<Vec<(i64, i64)>> {
    let mut stmt = conn.prepare("SELECT book_id, page FROM reading_progress")?;
    let rows = stmt.query_map([], |row| Ok((row.get(0)?, row.get(1)?)))?;
    let mut out = Vec::new();
    for row in rows {
        out.push(row?);
    }
    Ok(out)
}

/// Upsert the reading position (FEATURES 3.3.4). Called debounced from the
/// viewer when the page or zoom changes.
///
/// New saves are always in the physical-percentage basis (`zoom_basis = 2`):
/// the reader saves the physical zoom it currently displays, so a restored
/// legacy row is marked physical by [restore_for_scale] and every later save
/// here keeps it that way.
pub fn save(
    conn: &Connection,
    book_id: i64,
    page: i64,
    zoom: f64,
    view_mode: ViewMode,
) -> AppResult<()> {
    let changed = conn.execute(
        "INSERT INTO reading_progress \
            (book_id, page, zoom, view_mode, zoom_basis, updated_at) \
         VALUES (?1, ?2, ?3, ?4, 2, datetime('now')) \
         ON CONFLICT(book_id) DO UPDATE SET \
            page = excluded.page, \
            zoom = excluded.zoom, \
            view_mode = excluded.view_mode, \
            zoom_basis = 2, \
            updated_at = excluded.updated_at",
        params![book_id, page, zoom, view_mode.as_str()],
    )?;
    if changed == 0 {
        return Err(AppError::Internal("progress save affected 0 rows".into()));
    }
    Ok(())
}

/// Load saved progress for display. Legacy rows are converted exactly once
/// from the old logical-pixel basis to the physical-percentage basis.
///
/// `scale_factor` is the effective display scale `K` (physical pixels per
/// legacy logical pixel) supplied by the caller. The conversion
/// (`zoom / K`, clamped to the supported 0.1..=4.0 range) and the basis bump
/// are committed in one transaction: if the write fails, the error is
/// returned and no half-state is left behind, so the reader can abort opening.
pub fn restore_for_scale(
    conn: &Connection,
    book_id: i64,
    scale_factor: f64,
) -> AppResult<Option<ReadingProgress>> {
    if !scale_factor.is_finite() || scale_factor <= 0.0 {
        return Err(AppError::Internal(
            "invalid display scale factor for progress restore".into(),
        ));
    }
    let tx = conn.unchecked_transaction()?;
    let stored: Option<(ReadingProgress, i64)> = tx
        .query_row(
            "SELECT book_id, page, zoom, view_mode, updated_at, zoom_basis \
             FROM reading_progress WHERE book_id = ?1",
            params![book_id],
            |row| Ok((row_to_progress(row)?, row.get(5)?)),
        )
        .optional()?;

    let Some((mut progress, basis)) = stored else {
        tx.commit()?;
        return Ok(None);
    };
    if basis == 1 {
        let next = (progress.zoom / scale_factor).clamp(0.1, 4.0);
        let changed = tx.execute(
            "UPDATE reading_progress SET zoom = ?1, zoom_basis = 2 \
             WHERE book_id = ?2 AND zoom_basis = 1",
            params![next, book_id],
        )?;
        if changed != 1 {
            return Err(AppError::Internal(
                "legacy progress update changed no rows".into(),
            ));
        }
        progress.zoom = next;
    }
    tx.commit()?;
    Ok(Some(progress))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::schema::SCHEMA_SQL;
    use crate::models::progress::ViewMode;
    use rusqlite::{params, Connection};

    fn conn() -> Connection {
        let conn = Connection::open_in_memory().unwrap();
        conn.execute_batch(SCHEMA_SQL).unwrap();
        conn.execute(
            "INSERT INTO books (id, title, original_path, stored_path, file_type) \
             VALUES (1, 'b', '/o', '/s', 'pdf')",
            [],
        )
        .unwrap();
        conn
    }

    fn insert_legacy(conn: &Connection, zoom: f64) {
        conn.execute(
            "INSERT INTO reading_progress \
             (book_id, page, zoom, view_mode, zoom_basis, updated_at) \
             VALUES (1, 7, ?1, 'double_page', 1, '2020-01-01 00:00:00')",
            params![zoom],
        )
        .unwrap();
    }

    #[test]
    fn restore_converts_legacy_zoom_once_and_keeps_other_fields() {
        let conn = conn();
        insert_legacy(&conn, 2.4);

        let restored = restore_for_scale(&conn, 1, 1.5).unwrap().unwrap();
        assert!((restored.zoom - 1.6).abs() < 1e-9);
        assert_eq!(restored.page, 7);
        assert_eq!(restored.view_mode, ViewMode::DoublePage);
        assert_eq!(restored.updated_at, "2020-01-01 00:00:00");

        let basis: i64 = conn
            .query_row(
                "SELECT zoom_basis FROM reading_progress WHERE book_id = 1",
                [],
                |r| r.get(0),
            )
            .unwrap();
        assert_eq!(basis, 2);

        let again = restore_for_scale(&conn, 1, 4.0).unwrap().unwrap();
        assert!((again.zoom - 1.6).abs() < 1e-9);
    }

    #[test]
    fn restore_clamps_to_the_supported_zoom_range() {
        let conn = conn();
        insert_legacy(&conn, 0.3);
        assert!((restore_for_scale(&conn, 1, 4.0).unwrap().unwrap().zoom - 0.1).abs() < 1e-9);
        conn.execute("DELETE FROM reading_progress", []).unwrap();

        insert_legacy(&conn, 4.0);
        assert!((restore_for_scale(&conn, 1, 0.5).unwrap().unwrap().zoom - 4.0).abs() < 1e-9);
    }

    #[test]
    fn restore_rejects_invalid_scale_factors() {
        let conn = conn();
        for bad in [0.0, -1.0, f64::NAN, f64::INFINITY] {
            assert!(
                restore_for_scale(&conn, 1, bad).is_err(),
                "bad factor {bad}"
            );
        }
    }

    #[test]
    fn restore_returns_none_when_no_progress_exists() {
        let conn = conn();
        assert!(restore_for_scale(&conn, 1, 1.5).unwrap().is_none());
    }

    #[test]
    fn save_writes_physical_basis() {
        let conn = conn();
        save(&conn, 1, 3, 1.0, ViewMode::Single).unwrap();
        let (zoom, basis): (f64, i64) = conn
            .query_row(
                "SELECT zoom, zoom_basis FROM reading_progress WHERE book_id = 1",
                [],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )
            .unwrap();
        assert!((zoom - 1.0).abs() < 1e-9);
        assert_eq!(basis, 2);
    }

    #[test]
    fn restore_rolls_back_when_the_legacy_write_fails() {
        let conn = conn();
        insert_legacy(&conn, 2.4);
        // Force the basis-bump UPDATE to fail partway through the restore.
        conn.execute_batch(
            "CREATE TRIGGER fail_legacy_basis BEFORE UPDATE ON reading_progress \
             WHEN NEW.zoom_basis = 2 BEGIN SELECT RAISE(ABORT, 'injected failure'); END;",
        )
        .unwrap();

        let err = restore_for_scale(&conn, 1, 1.5).unwrap_err();
        assert!(err.to_string().contains("injected failure"), "{err}");

        // The conversion rolled back: no half-state (converted zoom, old basis).
        let (zoom, basis): (f64, i64) = conn
            .query_row(
                "SELECT zoom, zoom_basis FROM reading_progress WHERE book_id = 1",
                [],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )
            .unwrap();
        assert!((zoom - 2.4).abs() < 1e-9);
        assert_eq!(basis, 1);
    }

    #[test]
    fn restore_errors_when_the_legacy_update_changes_no_rows() {
        let conn = conn();
        insert_legacy(&conn, 2.4);
        conn.execute_batch(
            "CREATE TRIGGER ignore_legacy_basis BEFORE UPDATE ON reading_progress \
             BEGIN SELECT RAISE(IGNORE); END;",
        )
        .unwrap();

        let err = restore_for_scale(&conn, 1, 1.5).unwrap_err();
        assert!(
            err.to_string().contains("changed no rows"),
            "unexpected error: {err}"
        );

        let (zoom, basis): (f64, i64) = conn
            .query_row(
                "SELECT zoom, zoom_basis FROM reading_progress WHERE book_id = 1",
                [],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )
            .unwrap();
        assert!((zoom - 2.4).abs() < 1e-9);
        assert_eq!(basis, 1);
    }
}
