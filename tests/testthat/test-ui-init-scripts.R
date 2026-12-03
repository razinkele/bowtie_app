# Inline UI scripts must not call Shiny.setInputValue before Shiny connects:
# on page load (document.ready) the function does not exist yet, so the call
# throws "Shiny.setInputValue is not a function" and the input is never set.

test_that("storage_mode default is sent after Shiny connects, not on document.ready", {
  ui_src <- paste(readLines(file.path(find_app_root(), "ui.R"), warn = FALSE),
                  collapse = "\n")

  ready_blocks <- regmatches(
    ui_src,
    gregexpr("\\$\\(document\\)\\.ready\\(function\\(\\) \\{[^}]*\\}", ui_src)
  )[[1]]
  expect_false(any(grepl("setInputValue\\('storage_mode'", ready_blocks)))

  expect_match(ui_src, "shiny:connected[^}]*setInputValue\\('storage_mode'")
})
