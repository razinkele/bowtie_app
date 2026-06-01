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
