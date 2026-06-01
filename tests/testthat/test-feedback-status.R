# =============================================================================
# Feedback Storage / Status Layer Tests (Plan 1a)
# Sources ONLY feedback_storage.R to exercise the standalone seam (no Shiny).
# =============================================================================

# Source the unit under test directly from app root (helper-setup.R has run).
source(file.path(find_app_root(), "feedback_storage.R"), local = FALSE)

# ---- Fixture helpers --------------------------------------------------------

# Write a feedback JSON record into `dir`; returns its id.
write_fb <- function(dir, id, fields = list()) {
  rec <- utils::modifyList(
    list(
      id = id,
      timestamp = "2026-03-24 15:43:54",
      type = "bug", area = "workflow",
      subject = "Test subject", description = "Test description",
      priority = "medium", email = "", app_version = "5.7.0",
      session_id = "abcd1234"
    ),
    fields
  )
  writeLines(jsonlite::toJSON(rec, auto_unbox = TRUE, pretty = TRUE),
             file.path(dir, paste0(id, ".json")))
  id
}

new_fb_dir <- function() {
  d <- tempfile(pattern = "fb_")
  dir.create(d, recursive = TRUE)
  d
}

# ---- Task 1: foundations ----------------------------------------------------

test_that("status constants and id pattern are defined", {
  expect_setequal(VALID_FEEDBACK_STATUSES,
                  c("open", "in_progress", "resolved", "wont_fix", "duplicate"))
  expect_setequal(TERMINAL_FEEDBACK_STATUSES, c("resolved", "wont_fix", "duplicate"))
  expect_true(grepl(FEEDBACK_ID_PATTERN, "FB-20260324-154354-6373"))
  expect_false(grepl(FEEDBACK_ID_PATTERN, "../../etc/passwd"))
})

test_that("feedback_root locates the app root (contains global.R + app.R)", {
  root <- feedback_root()
  expect_true(file.exists(file.path(root, "global.R")))
  expect_true(file.exists(file.path(root, "app.R")))
})

test_that("read_feedback returns a record and defaults missing status to open", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373")  # legacy: no status field
  rec <- read_feedback("FB-20260324-154354-6373", feedback_dir = dir)
  expect_type(rec, "list")
  expect_identical(rec$subject, "Test subject")
  expect_identical(.normalize_status(rec$status), "open")
})

test_that("read_feedback rejects malformed / traversal ids and missing files", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  expect_null(read_feedback("../../etc/passwd", feedback_dir = dir))
  expect_null(read_feedback("not-an-id", feedback_dir = dir))
  expect_null(read_feedback("FB-20260324-154354-6373", feedback_dir = dir))  # not written
})

test_that("read_feedback normalizes JSON null / empty / NA status to open", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  # JSON null: write raw so the field is literally null
  writeLines('{"id":"FB-20260324-154354-6373","status":null,"subject":"s"}',
             file.path(dir, "FB-20260324-154354-6373.json"))
  expect_identical(read_feedback("FB-20260324-154354-6373", feedback_dir = dir)$status, "open")
  write_fb(dir, "FB-20260325-071802-7467", list(status = ""))
  expect_identical(read_feedback("FB-20260325-071802-7467", feedback_dir = dir)$status, "open")
  # direct normalizer checks: NA, and length != 1 (NULL / char(0) / multi-element)
  expect_identical(.normalize_status(NA_character_), "open")
  expect_identical(.normalize_status(NULL), "open")
  expect_identical(.normalize_status(character(0)), "open")
  expect_identical(.normalize_status(c("a", "b")), "open")  # must NOT error on length>1
})

test_that("read_feedback survives a multi-element status array (no length-2 if() crash)", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  writeLines('{"id":"FB-20260324-154354-6373","status":["a","b"],"subject":"s"}',
             file.path(dir, "FB-20260324-154354-6373.json"))
  rec <- read_feedback("FB-20260324-154354-6373", feedback_dir = dir)  # must not error
  expect_identical(rec$status, "open")
})

test_that("read_feedback returns NULL for non-list JSON (array/scalar) without crashing", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  writeLines("[1,2,3]", file.path(dir, "FB-20260324-154354-6373.json"))
  writeLines("42",      file.path(dir, "FB-20260325-071802-7467.json"))
  expect_null(read_feedback("FB-20260324-154354-6373", feedback_dir = dir))
  expect_null(read_feedback("FB-20260325-071802-7467", feedback_dir = dir))
})
