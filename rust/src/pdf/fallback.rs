//! Stub PDF implementation used when the `pdf` feature is disabled.
//!
//! All operations return an error directing the user to enable the feature.
//! The shared types in [`crate::pdf::types`] still compile, keeping the
//! FRB-generated Dart bindings valid.

use crate::error::{AppError, AppResult};
use crate::pdf::types::{CharBox, OutlineEntry, PageBitmap};

const NOT_BUILT: &str = "PDF support not compiled in (enable the `pdf` cargo feature)";

pub fn open(_path: &str) -> AppResult<i64> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

/// Stub: rendering needs the `pdf` feature.
pub fn render_page_file(_path: &str, _page: i64, _scale: f32) -> AppResult<PageBitmap> {
    Err(AppError::Internal("页面渲染需要 pdf 构建特性".into()))
}

pub fn render_page(_page: i64, _zoom: f32, _dpi_scale: f32) -> AppResult<PageBitmap> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

pub fn thumbnail(_page: i64, _max_size: u32) -> AppResult<PageBitmap> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

pub fn render_thumbnail_file(_path: &str, _page: i64, _max_size: u32) -> AppResult<PageBitmap> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

pub fn extract_text(_page: i64) -> AppResult<Vec<CharBox>> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

pub fn page_has_text(_page: i64) -> AppResult<bool> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

pub fn outline() -> AppResult<Vec<OutlineEntry>> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

pub fn close(_expected_path: &str) -> bool {
    false
}

pub fn extract_document_text(_path: &str) -> AppResult<Vec<String>> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

pub fn open_image(_path: &str) -> AppResult<i64> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

pub fn render_image(_page: i64, _zoom: f32, _dpi_scale: f32) -> AppResult<PageBitmap> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

pub fn thumbnail_image(_page: i64, _max_size: u32) -> AppResult<PageBitmap> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

pub fn extract_image_text(_page: i64) -> AppResult<Vec<CharBox>> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

pub fn page_image_has_text(_page: i64) -> AppResult<bool> {
    Err(AppError::Pdf(NOT_BUILT.into()))
}

pub fn close_image(_expected_path: &str) -> bool {
    false
}
