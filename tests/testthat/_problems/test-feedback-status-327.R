# Extracted from test-feedback-status.R:327

# prequel ----------------------------------------------------------------------
source(file.path(find_app_root(), "feedback_storage.R"), local = FALSE)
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
.expected_cols <- c("ID","Timestamp","Type","Area","Priority","Status",
                    "Subject","Description","Email","Version",
                    "Resolution_Note","Resolved_By","Resolved_At","Resolved_Version")

# test -------------------------------------------------------------------------
dir <- new_fb_dir()
on.exit(unlink(dir, recursive = TRUE))
mine <- write_fb(dir, "FB-20260301-000000-0001", list(timestamp = "2026-03-01 00:00:00"))
for (i in 1:12) {
    write_fb(dir, sprintf("FB-20260324-0000%02d-%04d", i, i),
             list(timestamp = sprintf("2026-03-24 00:00:%02d", i), session_id = "zzzz9999"))
  }
got <- recent_feedback_for(my_ids = mine, session_id = "none", feedback_dir = dir)
expect_equal(length(got), 1L)
expect_identical(got[[1]]$id, mine)
got2 <- recent_feedback_for(my_ids = NULL, session_id = "zzzz9999", n = 10, feedback_dir = dir)
expect_equal(length(got2), 10L)
expect_identical(got2[[1]]$id, "FB-20260324-000012-0012")
