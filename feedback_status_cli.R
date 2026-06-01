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
