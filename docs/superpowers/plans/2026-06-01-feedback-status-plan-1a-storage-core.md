# Feedback Status — Plan 1a (Storage Core) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the pure-R storage/status layer (`feedback_storage.R`) and its argv CLI wrapper (`feedback_status_cli.R`), proven to work standalone under bare `Rscript` with no Shiny loaded, fully unit-tested.

**Architecture:** A single dependency-free R file exposes `list_feedback()`, `read_feedback()`, and `update_feedback_status()` over the existing per-entry JSON files in `data/feedback/`. It defines its own `%||%`, locates the app root itself, validates ids against a regex, writes atomically via same-directory temp + checked `file.rename`, and never calls `log_*()` or `library()` (jsonlite is namespaced). A thin `feedback_status_cli.R` lets the resolver skill (Plan 2) mutate status via positional args + a note temp file, avoiding `Rscript -e` string interpolation.

**Tech Stack:** R 4.4.1, `jsonlite` (already an app dependency), `testthat` (3e). Windows + OneDrive-synced working tree.

**Reference spec:** `docs/superpowers/specs/2026-05-31-feedback-status-tracking-and-resolver-skill-design.md` (Part A2, Plan 1a).

---

## File Structure

- **Create `feedback_storage.R`** (repo root) — pure-R storage/status layer. One responsibility: read/list/update feedback records on disk. No Shiny, no logging, no `library()`.
- **Create `feedback_status_cli.R`** (repo root) — ~10-line argv wrapper around `update_feedback_status()` for the skill. One responsibility: turn command-line args + a note file into one status update and print the JSON result.
- **Create `tests/testthat/test-feedback-status.R`** — unit tests against a temp `feedback_dir` fixture; sources **only** `feedback_storage.R` to exercise the standalone seam.

Existing files are **not** modified in Plan 1a (Shiny wiring is Plan 1b).

### Data contract (locked here, consumed by Plan 1b/2)

`list_feedback()` returns a `data.frame` with **exactly these columns, in order**:

```
ID, Timestamp, Type, Area, Priority, Status, Subject, Description, Email,
Version, Resolution_Note, Resolved_By, Resolved_At, Resolved_Version
```

mapped from the JSON fields `id, timestamp, type, area, priority, status,
subject, description, email, app_version, resolution_note, resolved_by,
resolved_at, resolved_version`. `Description` is **not** truncated here. The
`resolution_log` field is **not** a column (full record only, via `read_feedback`).

### JSON id format

Generator (existing module): `paste0("FB-", format(Sys.time(),"%Y%m%d-%H%M%S"), "-", sample(1000:9999,1))`
→ e.g. `FB-20260324-154354-6373`. Regex: `^FB-[0-9]{8}-[0-9]{6}-[0-9]{4}$`.

---

## Task 1: `feedback_storage.R` foundations (constants, `%||%`, root resolver, status normalizer)

**Files:**
- Create: `feedback_storage.R`
- Test: `tests/testthat/test-feedback-status.R`

- [ ] **Step 1: Write the failing test**

Create `tests/testthat/test-feedback-status.R` with:

```r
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-status.R')"`
Expected: **ERROR (not a failed assertion)** — `cannot open file 'feedback_storage.R'`: the top-level `source()` at the top of the test file aborts before any `test_that` runs, because `feedback_storage.R` does not exist yet. This is the red step for Task 1.

- [ ] **Step 3: Write minimal implementation**

Create `feedback_storage.R`:

```r
# =============================================================================
# feedback_storage.R
# Pure-R storage/status layer for user feedback (data/feedback/*.json).
# NO Shiny dependency. Loadable standalone via bare Rscript:
#   - defines its own %||%
#   - locates the app root itself (no global needed)
#   - uses jsonlite:: namespaced (does NOT library(jsonlite))
#   - does NOT call log_*() (not loaded standalone); returns messages instead
# =============================================================================

`%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a

VALID_FEEDBACK_STATUSES    <- c("open", "in_progress", "resolved", "wont_fix", "duplicate")
TERMINAL_FEEDBACK_STATUSES <- c("resolved", "wont_fix", "duplicate")
FEEDBACK_ID_PATTERN        <- "^FB-[0-9]{8}-[0-9]{6}-[0-9]{4}$"
MAX_RESOLUTION_NOTE_CHARS  <- 4000

# Resolve the app root independent of cwd:
#  1. BOWTIE_APP_ROOT env override (deployment / tests)
#  2. walk up from cwd looking for the repo markers global.R + app.R
#  3. fall back to cwd
feedback_root <- function() {
  env <- Sys.getenv("BOWTIE_APP_ROOT", "")
  if (nzchar(env) && dir.exists(env)) return(normalizePath(env, mustWork = FALSE))
  cur <- normalizePath(getwd(), mustWork = FALSE)
  for (i in 0:5) {
    if (file.exists(file.path(cur, "global.R")) &&
        file.exists(file.path(cur, "app.R"))) return(cur)
    parent <- dirname(cur)
    if (identical(parent, cur)) break
    cur <- parent
  }
  normalizePath(getwd(), mustWork = FALSE)
}

feedback_dir_default <- function() file.path(feedback_root(), "data", "feedback")

# Normalize a possibly-missing status. Missing/empty/NA/malformed -> "open".
# A present-but-unknown SCALAR status string is preserved as-is so the admin can
# see and correct it (list view shows it; update_feedback_status can change it).
# length != 1 (NULL, character(0), or a multi-element array like {"status":["a","b"]})
# normalizes to "open" — this guard is REQUIRED: `if (is.na(s))` on a length>1
# vector errors with "'length = 2' in coercion to 'logical(1)'", and this call is
# outside the fromJSON tryCatch, so an unguarded multi-element status would crash
# the whole table/read.
.normalize_status <- function(s) {
  if (is.null(s) || length(s) != 1) return("open")
  if (is.na(s) || !nzchar(s)) return("open")
  s
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-status.R')"`
Expected: PASS (2 tests: constants, feedback_root).

- [ ] **Step 5: Commit**

```bash
git add feedback_storage.R tests/testthat/test-feedback-status.R
git commit -m "feat(feedback): storage layer foundations (constants, root resolver)"
```

---

## Task 2: `read_feedback()` with id validation

**Files:**
- Modify: `feedback_storage.R`
- Test: `tests/testthat/test-feedback-status.R`

- [ ] **Step 1: Write the failing test**

Append to `tests/testthat/test-feedback-status.R`:

```r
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-status.R')"`
Expected: 2 prior tests PASS (Task 1), the 2 new tests ERROR — `could not find function "read_feedback"`.

- [ ] **Step 3: Write minimal implementation**

Append to `feedback_storage.R`:

```r
# Read one full record (incl resolution_log). Returns NULL if id is malformed,
# the file is missing, or the JSON is unparseable. Status is normalized.
read_feedback <- function(id, feedback_dir = feedback_dir_default()) {
  if (is.null(id) || length(id) != 1 || is.na(id) || !grepl(FEEDBACK_ID_PATTERN, id)) {
    return(NULL)
  }
  path <- file.path(feedback_dir, paste0(id, ".json"))
  if (!file.exists(path)) return(NULL)
  rec <- tryCatch(jsonlite::fromJSON(readLines(path, warn = FALSE)),
                  error = function(e) NULL)
  if (is.null(rec) || !is.list(rec)) return(NULL)   # guard: array/scalar JSON -> no $-on-atomic crash
  rec$status <- .normalize_status(rec$status)
  rec
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-status.R')"`
Expected: PASS (4 tests).

- [ ] **Step 5: Commit**

```bash
git add feedback_storage.R tests/testthat/test-feedback-status.R
git commit -m "feat(feedback): read_feedback with id validation"
```

---

## Task 3: `list_feedback()` — typed empty frame, column contract, status default, filter

**Files:**
- Modify: `feedback_storage.R`
- Test: `tests/testthat/test-feedback-status.R`

- [ ] **Step 1: Write the failing test**

Append to `tests/testthat/test-feedback-status.R`:

```r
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-status.R')"`
Expected: prior tests PASS (Tasks 1–2), the new `list_feedback`/ordering/non-list tests ERROR — `could not find function "list_feedback"`.

- [ ] **Step 3: Write minimal implementation**

Append to `feedback_storage.R`:

```r
FEEDBACK_COLUMNS <- c("ID","Timestamp","Type","Area","Priority","Status",
                      "Subject","Description","Email","Version",
                      "Resolution_Note","Resolved_By","Resolved_At","Resolved_Version")

.empty_feedback_df <- function() {
  cols <- stats::setNames(rep(list(character(0)), length(FEEDBACK_COLUMNS)),
                          FEEDBACK_COLUMNS)
  df <- as.data.frame(cols, stringsAsFactors = FALSE)
  attr(df, "skipped_files") <- 0L
  df
}

# Flat data.frame, one row per entry, pinned column contract (Description NOT
# truncated; resolution_log excluded). Typed 0-row frame when empty/missing.
list_feedback <- function(status = NULL, feedback_dir = feedback_dir_default()) {
  if (!dir.exists(feedback_dir)) return(.empty_feedback_df())
  files <- list.files(feedback_dir, pattern = "\\.json$", full.names = TRUE)
  if (length(files) == 0) return(.empty_feedback_df())

  skipped <- 0L
  rows <- lapply(files, function(f) {
    rec <- tryCatch(jsonlite::fromJSON(readLines(f, warn = FALSE)),
                    error = function(e) NULL)
    if (is.null(rec) || !is.list(rec)) { skipped <<- skipped + 1L; return(NULL) }
    # NOTE: column order/count MUST match FEEDBACK_COLUMNS (the Task 3 column-
    # contract test asserts names(df) == the same list, catching any drift).
    data.frame(
      ID = rec$id %||% "",
      Timestamp = rec$timestamp %||% "",
      Type = rec$type %||% "",
      Area = rec$area %||% "",
      Priority = rec$priority %||% "",
      Status = .normalize_status(rec$status),
      Subject = rec$subject %||% "",
      Description = rec$description %||% "",
      Email = rec$email %||% "",
      Version = rec$app_version %||% "",
      Resolution_Note = rec$resolution_note %||% "",
      Resolved_By = rec$resolved_by %||% "",
      Resolved_At = rec$resolved_at %||% "",
      Resolved_Version = rec$resolved_version %||% "",
      stringsAsFactors = FALSE
    )
  })
  rows <- Filter(Negate(is.null), rows)
  df <- if (length(rows) == 0) .empty_feedback_df() else do.call(rbind, rows)
  if (!is.null(status) && nrow(df) > 0) {
    df <- df[df$Status == status, , drop = FALSE]
  }
  df <- df[order(df$Timestamp, decreasing = TRUE), , drop = FALSE]
  attr(df, "skipped_files") <- skipped
  df
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-status.R')"`
Expected: PASS (8 tests).

- [ ] **Step 5: Commit**

```bash
git add feedback_storage.R tests/testthat/test-feedback-status.R
git commit -m "feat(feedback): list_feedback with pinned column contract"
```

---

## Task 4: `update_feedback_status()` + atomic write (validation, transitions, reopen, log)

**Files:**
- Modify: `feedback_storage.R`
- Test: `tests/testthat/test-feedback-status.R`

- [ ] **Step 1: Write the failing test**

Append to `tests/testthat/test-feedback-status.R`:

```r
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
  expect_identical(rec$resolved_version, "unknown")   # APP_VERSION not defined here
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-status.R')"`
Expected: prior tests PASS (Tasks 1–3), the new `update_feedback_status` tests ERROR — `could not find function "update_feedback_status"`.

- [ ] **Step 3: Write minimal implementation**

Append to `feedback_storage.R`:

```r
# Atomic write: temp file in the SAME directory (intra-volume rename), checked
# rename. On failure (e.g. OneDrive lock) clean up and return FALSE — NO
# file.copy fallback (it is not atomic).
.atomic_write_json <- function(record, target, feedback_dir) {
  tmp <- tempfile(tmpdir = feedback_dir, fileext = ".json.tmp")
  wrote <- tryCatch({
    writeLines(jsonlite::toJSON(record, auto_unbox = TRUE, pretty = TRUE), tmp)
    TRUE
  }, error = function(e) FALSE)
  if (!wrote) { if (file.exists(tmp)) unlink(tmp); return(FALSE) }
  if (!file.rename(tmp, target)) { if (file.exists(tmp)) unlink(tmp); return(FALSE) }
  TRUE
}

# Update one record's status. Returns list(success, message, record).
# Never stop()s on the validation paths.
update_feedback_status <- function(id, new_status, note = "", resolved_by = "",
                                   version = NULL,
                                   feedback_dir = feedback_dir_default()) {
  if (is.null(id) || length(id) != 1 || is.na(id) || !grepl(FEEDBACK_ID_PATTERN, id)) {
    return(list(success = FALSE, message = "Invalid feedback id.", record = NULL))
  }
  if (!is.character(new_status) || length(new_status) != 1 ||
      !new_status %in% VALID_FEEDBACK_STATUSES) {
    return(list(success = FALSE,
                message = paste("Invalid status:", new_status %||% "NULL"),
                record = NULL))
  }
  note <- note %||% ""
  if (nchar(note) > MAX_RESOLUTION_NOTE_CHARS) {
    return(list(success = FALSE, message = "Resolution note too long.", record = NULL))
  }
  rec <- read_feedback(id, feedback_dir)
  if (is.null(rec)) {
    return(list(success = FALSE, message = "Feedback not found.", record = NULL))
  }

  if (is.null(version) || !nzchar(version %||% "")) {
    version <- if (exists("APP_VERSION")) APP_VERSION else "unknown"
  }
  resolved_by <- resolved_by %||% ""
  old_status  <- .normalize_status(rec$status)
  ts          <- format(Sys.time(), "%Y-%m-%d %H:%M:%S")

  rec$status     <- new_status
  rec$updated_at <- ts
  if (new_status %in% TERMINAL_FEEDBACK_STATUSES) {
    rec$resolution_note  <- note
    rec$resolved_at      <- ts
    rec$resolved_by      <- resolved_by
    rec$resolved_version <- version
  } else {
    rec$resolution_note  <- ""
    rec$resolved_at      <- ""
    rec$resolved_by      <- ""
    rec$resolved_version <- ""
  }

  # Collapse the note to ONE physical line for the log (a note may contain
  # newlines — esp. via the CLI note-file — which would corrupt the line-
  # delimited resolution_log and inflate any line count). The full multi-line
  # note is preserved in rec$resolution_note above.
  note_one_line <- gsub("[\r\n]+", " ", note)
  line <- sprintf("%s %s: %s->%s (%s)", ts,
                  if (nzchar(resolved_by)) resolved_by else "?",
                  old_status, new_status, note_one_line)
  prev <- rec$resolution_log %||% ""
  rec$resolution_log <- if (nzchar(prev)) paste(prev, line, sep = "\n") else line

  ok <- .atomic_write_json(rec, file.path(feedback_dir, paste0(id, ".json")), feedback_dir)
  if (!ok) {
    return(list(success = FALSE,
                message = "Could not write feedback file (locked?); try again.",
                record = NULL))
  }
  list(success = TRUE,
       message = paste0("Status updated to '", new_status, "'."),
       record = rec)
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-status.R')"`
Expected: PASS (14 tests).

- [ ] **Step 5: Commit**

```bash
git add feedback_storage.R tests/testthat/test-feedback-status.R
git commit -m "feat(feedback): update_feedback_status with atomic write + resolution log"
```

---

## Task 5: `feedback_status_cli.R` argv wrapper

**Files:**
- Create: `feedback_status_cli.R`
- Test: `tests/testthat/test-feedback-status.R`

- [ ] **Step 1: Write the failing test**

Append to `tests/testthat/test-feedback-status.R`. This test shells out to a real
`Rscript` process (proving the CLI works standalone), passing the note via a temp
file. `BOWTIE_APP_ROOT` is set so `feedback_dir_default()` is irrelevant — the CLI
is invoked with cwd = app root and an explicit feedback dir via env is not needed
because the test points the CLI at a temp dir through a wrapper note: instead we
verify the CLI writes to `data/feedback` under a temp root.

```r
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-status.R')"`
Expected: the new test SKIPs (CLI not created) — confirm it skips rather than errors.

- [ ] **Step 3: Write minimal implementation**

Create `feedback_status_cli.R`:

```r
#!/usr/bin/env Rscript
# =============================================================================
# feedback_status_cli.R
# argv: <id> <new_status> [note_file] [resolved_by]
# Thin wrapper so the resolver skill can update status WITHOUT interpolating
# free text into `Rscript -e` (CLAUDE.md shell rules: no $(), no >, no inline #).
# Run from the repo root. The note (which may contain newlines / # / $) is read
# from a file, never the command line.
# =============================================================================
if (!file.exists("feedback_storage.R")) {
  stop("feedback_status_cli.R must be run from the repo root (feedback_storage.R not found)")
}
a <- commandArgs(trailingOnly = TRUE)
if (length(a) < 2) {
  stop("usage: Rscript feedback_status_cli.R <id> <new_status> [note_file] [resolved_by]")
}
source("feedback_storage.R")

note <- if (length(a) >= 3 && nzchar(a[3]) && file.exists(a[3])) {
  paste(readLines(a[3], warn = FALSE), collapse = "\n")
} else ""
resolved_by <- if (length(a) >= 4 && nzchar(a[4])) a[4] else "skill"

res <- update_feedback_status(a[1], a[2], note = note, resolved_by = resolved_by)
cat(jsonlite::toJSON(res, auto_unbox = TRUE))
if (!isTRUE(res$success)) quit(status = 1L)
```

- [ ] **Step 4: Run test to verify it passes**

Run: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-status.R')"`
Expected: all prior tests PASS plus this new CLI test PASS. If the local `Rscript` is not reachable by `system2`, `skip()`-guard this test (the standalone CLI load is still covered by Task 6).

- [ ] **Step 5: Commit**

```bash
git add feedback_status_cli.R tests/testthat/test-feedback-status.R
git commit -m "feat(feedback): argv CLI wrapper for status updates"
```

---

## Task 6: Standalone-seam verification (acceptance gate)

**Files:**
- No new files. Verification + docs only.

- [ ] **Step 1: Prove `feedback_storage.R` loads with NO Shiny and NO global.R**

Run from the repo root:

```bash
Rscript -e "source('feedback_storage.R'); cat('ok:', exists('list_feedback'), exists('read_feedback'), exists('update_feedback_status'), exists('feedback_root'), '\n')"
```

Expected output: `ok: TRUE TRUE TRUE TRUE` (no "could not find function `%||%`", no
"could not find function `log_*`", no library load messages).

- [ ] **Step 2: Smoke-test the CLI from repo root without mutating live data**

The full CLI happy-path (argv + multi-line note file + status write) is already
proven by the Task 5 test against a temp root. Here, just confirm the CLI loads
standalone and the no-found path fails cleanly against the **real** dir — using a
valid-format id that does not exist, so **nothing is written**. Run from repo root:

```bash
Rscript feedback_status_cli.R FB-00000000-000000-0000 resolved
```

Expected: prints `{"success":false,"message":"Feedback not found.",...}` and exits
non-zero. (Proves the CLI parses argv, sources `feedback_storage.R` standalone, and
the validation path returns cleanly; the live `data/feedback/` is untouched.)

- [ ] **Step 3: Run the full new test file once more and confirm green**

Run: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-status.R')"`
Expected: all tests PASS (or the one CLI `system2` test SKIPs if `Rscript` is
unavailable to `system2`).

- [ ] **Step 4: Confirm the file is picked up by the suite runner**

Run: `Rscript -e "testthat::test_dir('tests/testthat', filter = 'feedback-status')"`
Expected: the new file is discovered and runs. (No registration needed — testthat
auto-discovers `test-*.R`.)

- [ ] **Step 5: Commit (docs/cleanup only, if anything changed)**

```bash
git add -A
git commit -m "test(feedback): verify standalone storage seam (Plan 1a acceptance)"
```

If nothing changed in this task, skip the commit.

---

## Acceptance criteria (Plan 1a complete when all true)

- [ ] `Rscript -e "source('feedback_storage.R'); ..."` loads with no Shiny/global.R and no missing-symbol errors (Task 6 Step 1).
- [ ] The CLI happy-path (argv + multi-line note file → `{"success":true,...}`) passes via the Task 5 test against a temp root; the no-found path returns `{"success":false,...}` from repo root (Task 6 Step 2).
- [ ] `tests/testthat/test-feedback-status.R` passes (~22 `test_that` blocks / 60+ assertions; verified green end-to-end in a sandbox dry-run. The one `system2` CLI test may skip if `Rscript` is unavailable to `system2`).
- [ ] `feedback_storage.R` contains no `library(...)`, no `log_*()`, no `message()/print()/warning()` for control flow, and all jsonlite calls are `jsonlite::`-namespaced.
- [ ] No file outside `feedback_dir` is ever read or written (id-regex + same-dir temp).

## Hand-off notes for Plan 1b / Plan 2 (seam verified, no 1a rework needed)

A forward-compatibility review confirmed 1a's outputs satisfy 1b/2. Carry these
into those plans (they are NOT changes to 1a):

- **DT reindex (1b):** with `Status` inserted at index 5 (0-based), the existing
  module's `columnDefs` 300px width target at index 6 (was `Description`) now
  points at `Subject` — move it to index 7, and add a narrow width target for the
  `Status` badge at index 5. `order = list(list(1, "desc"))` (Timestamp) is
  unaffected (Timestamp stays index 1).
- **Export vs truncation (1b):** `list_feedback()` returns `Description`
  **untruncated** and includes the resolution fields. The 1b wrapper truncates
  `Description` to 200 for the *table* only; the CSV download handler should use
  the untruncated frame, and must **never truncate `Resolution_Note`** (the spec
  requires near-cap notes to survive the `sanitize_excel_text` path).
- **APP_VERSION (1b):** call `update_feedback_status(...)` **without** a `version`
  arg — it defaults internally via `if (exists("APP_VERSION"))`, which resolves to
  the app global at Shiny runtime. Do not pass `version = ""`.
- **CLI contract (Plan 2):** use the **actual Task-5 CLI** here (usage guard +
  `quit(status = 1L)` on failure), not the spec's looser inline sketch. The skill
  must treat a **non-zero exit code** as failure (in addition to parsing the JSON
  `success` field). Arg order, `resolved_by` defaulting to `"skill"`, and the
  row-records JSON from `list_feedback()` all match Part B's commands.
- **Cosmetic:** `resolution_log` lines use ASCII `->`; spec A1 shows `→`. Tests do
  not depend on the glyph; align if desired.

## Notes for the implementer

- **Execution order:** Tasks 1–6 are **sequential, not parallelizable** — they
  share two append-only targets (`feedback_storage.R` and the single growing test
  file). Each later task's tests reference fixtures (`write_fb`, `new_fb_dir`)
  defined in Task 1. Do not recreate either file from scratch in a later task.
- **cwd precondition:** every `Run:`/`git` command assumes **cwd = repo root**
  (this harness sets it automatically; otherwise `cd` there first). The repo path
  contains spaces, so the relative-path commands are deliberately used to avoid
  quoting issues — keep them relative.
- **Commit trailer:** end every commit message with the harness-required trailer
  `Co-Authored-By: Claude Opus 4.8 (1M context) <noreply@anthropic.com>` (omitted
  from the per-task blocks above for brevity).
- **testthat version:** requires testthat ≥ 3.0 (3e). On 3.x, `test_file()` loads
  `helper-*.R` from the test dir (verified), so `find_app_root()` is available in
  the test. On a pre-3.0 testthat it would not be — use the project test runner.
- **Do NOT modify** `feedback_module.R`, `ui_content_sections.R`, or `global.R` in
  Plan 1a — that is Plan 1b. This plan ships a self-contained, separately testable
  storage layer.
- `helper-setup.R` runs before every test and loads `jsonlite` + a global `%||%`
  from other modules. That is fine — `feedback_storage.R` redefines its own `%||%`
  (identical behavior). The *true* standalone proof is Task 6 Step 1 (fresh
  `Rscript` process), not the testthat run.
- Windows/OneDrive: if `file.rename` ever returns `FALSE` during manual testing,
  it usually means the JSON file is open in an editor or mid-sync — close it and
  retry; the function correctly returns `success = FALSE` rather than corrupting.
- Commit messages: this repo's pre-commit hook runs; do not use `--no-verify`
  unless it fails for an unrelated reason (per project memory, Rscript-on-PATH can
  be an issue for the hook).
