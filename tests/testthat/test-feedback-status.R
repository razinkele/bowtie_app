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
