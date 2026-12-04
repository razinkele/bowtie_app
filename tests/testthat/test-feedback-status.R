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

.expected_cols <- c("ID","Timestamp","Type","Area","Priority","Status",
                    "Subject","Description","Email","Version",
                    "Resolution_Note","Resolved_By","Resolved_At","Resolved_Version")

test_that("list_feedback returns a typed 0-row frame when dir missing or empty", {
  empty <- list_feedback(feedback_dir = file.path(tempdir(), "does-not-exist-xyz"))
  expect_s3_class(empty, "data.frame")
  expect_identical(names(empty), .expected_cols)
  expect_equal(nrow(empty), 0)
})

test_that("list_feedback exposes the pinned column contract and defaults status", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373")                       # legacy, no status
  write_fb(dir, "FB-20260325-071802-7467", list(status = "resolved"))
  df <- list_feedback(feedback_dir = dir)
  expect_identical(names(df), .expected_cols)
  expect_equal(nrow(df), 2)
  expect_setequal(df$Status, c("open", "resolved"))
})

test_that("list_feedback filters by status and never crashes on a bad status string", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373", list(status = "open"))
  write_fb(dir, "FB-20260325-071802-7467", list(status = "weird-status"))
  open_only <- list_feedback(status = "open", feedback_dir = dir)
  expect_equal(nrow(open_only), 1)
  all_rows <- list_feedback(feedback_dir = dir)         # must not crash on "weird-status"
  expect_true("weird-status" %in% all_rows$Status)
})

test_that("list_feedback skips unparseable and non-list JSON files (counted in attr)", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373")
  writeLines("{ not valid json", file.path(dir, "FB-20269999-999999-9999.json"))
  writeLines("[1,2,3]",          file.path(dir, "FB-20269998-999999-9998.json"))  # valid JSON, non-list
  df <- list_feedback(feedback_dir = dir)
  expect_equal(nrow(df), 1)
  expect_equal(attr(df, "skipped_files"), 2L)
})

test_that("list_feedback orders rows by Timestamp, newest first", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373", list(timestamp = "2026-03-24 15:43:54"))
  write_fb(dir, "FB-20260325-071802-7467", list(timestamp = "2026-03-25 07:18:02"))
  df <- list_feedback(feedback_dir = dir)
  expect_identical(df$ID[1], "FB-20260325-071802-7467")  # newer first
})

test_that("update_feedback_status rejects invalid id, status, and over-long note", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373")
  expect_false(update_feedback_status("bad id", "resolved", feedback_dir = dir)$success)
  expect_false(update_feedback_status("../../x", "resolved", feedback_dir = dir)$success)
  expect_false(update_feedback_status("FB-20260324-154354-6373", "bogus", feedback_dir = dir)$success)
  long <- paste(rep("x", MAX_RESOLUTION_NOTE_CHARS + 1), collapse = "")
  expect_false(update_feedback_status("FB-20260324-154354-6373", "resolved",
                                      note = long, feedback_dir = dir)$success)
  # nothing outside the dir was created
  expect_equal(length(list.files(dir, pattern = "\\.json$")), 1)
})

test_that("update_feedback_status returns FALSE for a missing record", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  res <- update_feedback_status("FB-20260324-154354-6373", "resolved", feedback_dir = dir)
  expect_false(res$success)
})

test_that("terminal transition writes resolved_* and defaults version to unknown", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373")
  res <- update_feedback_status("FB-20260324-154354-6373", "resolved",
                                note = "fixed it", resolved_by = "skill",
                                feedback_dir = dir)
  expect_true(res$success)
  rec <- read_feedback("FB-20260324-154354-6373", feedback_dir = dir)
  expect_identical(rec$status, "resolved")
  expect_identical(rec$resolution_note, "fixed it")
  expect_identical(rec$resolved_by, "skill")
  # Plan asserts "unknown" (standalone seam). In this repo's test harness,
  # helper-setup.R sources constants.R which defines APP_VERSION = "5.7.0", so
  # update_feedback_status() correctly resolves to it via exists("APP_VERSION").
  # Both behaviors are correct; assert the value matching the loaded environment.
  expect_identical(rec$resolved_version,
                   if (exists("APP_VERSION")) APP_VERSION else "unknown")
  expect_true(nzchar(rec$resolved_at))
  expect_true(nzchar(rec$updated_at))
})

test_that("reopen clears resolved_* but keeps the log line", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373")
  update_feedback_status("FB-20260324-154354-6373", "resolved",
                         note = "done", resolved_by = "admin", feedback_dir = dir)
  res <- update_feedback_status("FB-20260324-154354-6373", "open",
                                note = "regressed", resolved_by = "admin",
                                feedback_dir = dir)
  expect_true(res$success)
  rec <- read_feedback("FB-20260324-154354-6373", feedback_dir = dir)
  expect_identical(rec$status, "open")
  expect_identical(rec$resolution_note, "")
  expect_identical(rec$resolved_at, "")
  expect_true(grepl("resolved", rec$resolution_log))   # prior transition retained
  expect_true(grepl("regressed", rec$resolution_log))
})

test_that("resolution_log accumulates one line per transition (incl same-status)", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373")
  count_lines <- function() {
    rec <- read_feedback("FB-20260324-154354-6373", feedback_dir = dir)
    if (is.null(rec$resolution_log) || !nzchar(rec$resolution_log)) 0L
    else length(strsplit(rec$resolution_log, "\n", fixed = TRUE)[[1]])
  }
  update_feedback_status("FB-20260324-154354-6373", "in_progress", feedback_dir = dir)
  expect_equal(count_lines(), 1)
  ua1 <- read_feedback("FB-20260324-154354-6373", feedback_dir = dir)$updated_at
  Sys.sleep(1.05)  # ensure a distinct second-resolution timestamp
  update_feedback_status("FB-20260324-154354-6373", "in_progress", feedback_dir = dir) # same status
  expect_equal(count_lines(), 2)
  ua2 <- read_feedback("FB-20260324-154354-6373", feedback_dir = dir)$updated_at
  expect_false(identical(ua1, ua2))  # same-status still bumps updated_at
  update_feedback_status("FB-20260324-154354-6373", "resolved", feedback_dir = dir)
  expect_equal(count_lines(), 3)
})

test_that("a multi-line note stays one line in resolution_log (count not inflated)", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373")
  update_feedback_status("FB-20260324-154354-6373", "resolved",
                         note = "line one\nline two\nline three", feedback_dir = dir)
  rec <- read_feedback("FB-20260324-154354-6373", feedback_dir = dir)
  expect_equal(length(strsplit(rec$resolution_log, "\n", fixed = TRUE)[[1]]), 1)  # one transition
  expect_identical(rec$resolution_note, "line one\nline two\nline three")        # full note preserved
})

test_that("an unknown on-disk status can still be corrected by update_feedback_status", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373", list(status = "weird-status"))
  res <- update_feedback_status("FB-20260324-154354-6373", "open", feedback_dir = dir)
  expect_true(res$success)
  expect_identical(read_feedback("FB-20260324-154354-6373", feedback_dir = dir)$status, "open")
})

test_that("on-disk JSON stores scalars (not 1-element arrays) — format pin", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373")
  update_feedback_status("FB-20260324-154354-6373", "resolved", note = "n", feedback_dir = dir)
  raw <- paste(readLines(file.path(dir, "FB-20260324-154354-6373.json")), collapse = "\n")
  expect_match(raw, '"status": ?"resolved"')   # scalar, NOT "status":["resolved"]
  parsed <- jsonlite::fromJSON(raw, simplifyVector = FALSE)
  expect_length(parsed$status, 1)
})

test_that("atomic write leaves valid JSON and no .tmp orphan; unicode note survives", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373")
  update_feedback_status("FB-20260324-154354-6373", "resolved",
                         note = "café — naïve fix ✅", feedback_dir = dir)
  expect_equal(length(list.files(dir, pattern = "\\.tmp")), 0)
  rec <- read_feedback("FB-20260324-154354-6373", feedback_dir = dir)  # re-parse must succeed
  expect_true(grepl("caf", rec$resolution_note))
})

test_that("feedback_status_cli.R updates status from argv + note file", {
  root <- find_app_root()
  cli  <- file.path(root, "feedback_status_cli.R")
  skip_if(!file.exists(cli), "feedback_status_cli.R not created yet")

  # Temp app root containing the CLI's required marker + a feedback dir.
  tmp_root <- tempfile(pattern = "cli_root_"); dir.create(tmp_root)
  on.exit(unlink(tmp_root, recursive = TRUE), add = TRUE)
  file.create(file.path(tmp_root, "global.R"), file.path(tmp_root, "app.R"))
  file.copy(file.path(root, "feedback_storage.R"),
            file.path(tmp_root, "feedback_storage.R"))
  file.copy(cli, file.path(tmp_root, "feedback_status_cli.R"))
  fb_dir <- file.path(tmp_root, "data", "feedback"); dir.create(fb_dir, recursive = TRUE)
  write_fb(fb_dir, "FB-20260324-154354-6373")

  note_file <- file.path(tmp_root, "note.txt")
  writeLines(c("multi-line", "note with # hash and $dollar"), note_file)

  # base R system2() has no `wd` arg — run the child with cwd = tmp_root via setwd.
  # Restore cwd BEFORE the unlink(tmp_root) on.exit fires (after=FALSE prepends),
  # else Windows can't delete the dir that is still the cwd.
  old_wd <- setwd(tmp_root); on.exit(setwd(old_wd), add = TRUE, after = FALSE)
  # system2(env=) is a no-op on Windows (passes "VAR=val" as a literal arg) — set
  # the env var in the PARENT instead. (Not strictly needed here since the marker
  # files make feedback_root() resolve to tmp_root, but kept for robustness.)
  Sys.setenv(BOWTIE_APP_ROOT = tmp_root); on.exit(Sys.unsetenv("BOWTIE_APP_ROOT"), add = TRUE)
  out <- system2("Rscript",
                 args = c("feedback_status_cli.R", "FB-20260324-154354-6373",
                          "resolved", note_file, "skill"),   # bare path; system2 quotes
                 stdout = TRUE, stderr = TRUE)
  res <- jsonlite::fromJSON(paste(out, collapse = ""))
  expect_true(isTRUE(res$success))

  rec <- read_feedback("FB-20260324-154354-6373", feedback_dir = fb_dir)
  expect_identical(rec$status, "resolved")
  expect_true(grepl("hash", rec$resolution_note))
})

# ---- CodeRabbit review fixes (PR #15) ---------------------------------------

test_that("list_feedback survives multi-element fields (no recycling, no abort)", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  write_fb(dir, "FB-20260324-154354-6373", list(subject = c("a", "b")))
  write_fb(dir, "FB-20260324-154355-6374",
           list(subject = c("a", "b"), description = c("x", "y", "z")))
  write_fb(dir, "FB-20260324-154356-6375")
  df <- list_feedback(feedback_dir = dir)
  expect_equal(nrow(df), 3)                       # one row per file, never recycled
  expect_equal(sum(df$Subject == ""), 2L)         # non-scalar values blanked
  expect_true("Test subject" %in% df$Subject)
})

test_that("recent_feedback_for filters to this browser BEFORE taking the newest n", {
  dir <- new_fb_dir(); on.exit(unlink(dir, recursive = TRUE))
  # recent_feedback_for orders by file mtime; files written in one burst can share
  # an mtime, so set them explicitly (mine oldest, then 1..12 a minute apart).
  base <- as.POSIXct("2026-03-24 00:00:00", tz = "UTC")
  mine <- write_fb(dir, "FB-20260301-000000-0001", list(timestamp = "2026-03-01 00:00:00"))
  Sys.setFileTime(file.path(dir, paste0(mine, ".json")), base - 86400)
  for (i in 1:12) {
    id <- write_fb(dir, sprintf("FB-20260324-0000%02d-%04d", i, i),
                   list(timestamp = sprintf("2026-03-24 00:00:%02d", i), session_id = "zzzz9999"))
    Sys.setFileTime(file.path(dir, paste0(id, ".json")), base + 60 * i)
  }
  got <- recent_feedback_for(my_ids = mine, session_id = "none", feedback_dir = dir)
  expect_equal(length(got), 1L)
  expect_identical(got[[1]]$id, mine)
  # falls back to session id when no stored ids; newest first; capped at n
  got2 <- recent_feedback_for(my_ids = NULL, session_id = "zzzz9999", n = 10, feedback_dir = dir)
  expect_equal(length(got2), 10L)
  expect_identical(got2[[1]]$id, "FB-20260324-000012-0012")
})

run_cli_in_tmp <- function(args) {
  root <- find_app_root()
  tmp_root <- tempfile(pattern = "cli_root_"); dir.create(tmp_root)
  file.create(file.path(tmp_root, "global.R"), file.path(tmp_root, "app.R"))
  file.copy(file.path(root, "feedback_storage.R"), file.path(tmp_root, "feedback_storage.R"))
  file.copy(file.path(root, "feedback_status_cli.R"), file.path(tmp_root, "feedback_status_cli.R"))
  fb_dir <- file.path(tmp_root, "data", "feedback"); dir.create(fb_dir, recursive = TRUE)
  write_fb(fb_dir, "FB-20260324-154354-6373")
  old_wd <- setwd(tmp_root); on.exit(setwd(old_wd))
  out <- suppressWarnings(system2("Rscript", args = c("feedback_status_cli.R", args),
                                  stdout = TRUE, stderr = TRUE))
  list(status = attr(out, "status") %||% 0L, out = out, fb_dir = fb_dir, root = tmp_root)
}

test_that("CLI fails (and writes nothing) when the note file does not exist", {
  r <- run_cli_in_tmp(c("FB-20260324-154354-6373", "resolved", "no_such_note.txt", "skill"))
  on.exit(unlink(r$root, recursive = TRUE))
  expect_true(r$status != 0L)
  expect_identical(read_feedback("FB-20260324-154354-6373", feedback_dir = r$fb_dir)$status, "open")
})

test_that("CLI refuses a terminal status without a resolution note", {
  r <- run_cli_in_tmp(c("FB-20260324-154354-6373", "resolved"))
  on.exit(unlink(r$root, recursive = TRUE))
  expect_true(r$status != 0L)
  expect_identical(read_feedback("FB-20260324-154354-6373", feedback_dir = r$fb_dir)$status, "open")
})

test_that("CLI still allows a non-terminal status without a note", {
  r <- run_cli_in_tmp(c("FB-20260324-154354-6373", "in_progress"))
  on.exit(unlink(r$root, recursive = TRUE))
  expect_equal(r$status, 0L)
  expect_identical(read_feedback("FB-20260324-154354-6373", feedback_dir = r$fb_dir)$status, "in_progress")
})
