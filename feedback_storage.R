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

# Coerce a JSON field to one string: NULL, NA, empty or multi-element -> "".
.scalar <- function(x) {
  if (is.null(x) || length(x) != 1 || is.na(x)) "" else as.character(x)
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
    # Every field goes through .scalar(): a hand-edited array value (e.g.
    # "subject": ["a","b"]) would otherwise recycle into extra rows or abort
    # data.frame() with "differing number of rows".
    tryCatch(data.frame(
      ID = .scalar(rec$id),
      Timestamp = .scalar(rec$timestamp),
      Type = .scalar(rec$type),
      Area = .scalar(rec$area),
      Priority = .scalar(rec$priority),
      Status = .normalize_status(rec$status),
      Subject = .scalar(rec$subject),
      Description = .scalar(rec$description),
      Email = .scalar(rec$email),
      Version = .scalar(rec$app_version),
      Resolution_Note = .scalar(rec$resolution_note),
      Resolved_By = .scalar(rec$resolved_by),
      Resolved_At = .scalar(rec$resolved_at),
      Resolved_Version = .scalar(rec$resolved_version),
      stringsAsFactors = FALSE
    ), error = function(e) { skipped <<- skipped + 1L; NULL })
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

# The newest `n` records submitted from this browser: matched on the stored ids
# (localStorage) or, when none are stored yet, on the session id. Filtering
# happens BEFORE the cap, so newer records from other browsers cannot push this
# browser's submissions out of the list. Returns a list of parsed records.
recent_feedback_for <- function(my_ids = NULL, session_id = NULL, n = 10L,
                                feedback_dir = feedback_dir_default()) {
  if (!dir.exists(feedback_dir)) return(list())
  files <- list.files(feedback_dir, pattern = "\\.json$", full.names = TRUE)
  if (length(files) == 0) return(list())
  files <- files[order(file.info(files)$mtime, decreasing = TRUE)]
  use_ids <- !is.null(my_ids) && length(my_ids) > 0
  out <- list()
  for (f in files) {
    rec <- tryCatch(jsonlite::fromJSON(readLines(f, warn = FALSE)),
                    error = function(e) NULL)
    if (is.null(rec) || !is.list(rec)) next
    mine <- if (use_ids) {
      .scalar(rec$id) %in% my_ids
    } else {
      !is.null(session_id) && nzchar(.scalar(rec$session_id)) &&
        identical(.scalar(rec$session_id), session_id)
    }
    if (isTRUE(mine) && nzchar(.scalar(rec$id))) out[[length(out) + 1L]] <- rec
    if (length(out) >= n) break
  }
  out
}
