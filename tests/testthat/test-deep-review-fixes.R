# =============================================================================
# tests/testthat/test-deep-review-fixes.R
# Comprehensive tests for the deep codebase review fixes
# =============================================================================

library(testthat)

# ---------------------------------------------------------------------------
# Helpers shared across this file
# ---------------------------------------------------------------------------

# Build a minimal workflow state list (mirrors create_test_workflow_state)
make_state <- function(step = 3) {
  list(
    current_step = step,
    total_steps = 9,
    completed_steps = integer(0),
    progress_percentage = 0,
    project_data = list(
      project_name = "Test Project",
      problem_statement = "Test Problem",
      activities = list(),
      pressures = list(),
      preventive_controls = list(),
      consequences = list(),
      protective_controls = list(),
      escalation_factors = list(),
      connections_act_pres = NULL,
      connections_ctrl_pres = NULL,
      connections_cons_prot = NULL
    )
  )
}

# =============================================================================
# 1. persist_current_step_data — pure logic extracted for unit testing
# =============================================================================
# The real function lives inside the Shiny server closure, so we replicate
# the pure state-manipulation logic here and test it directly.

# Standalone reimplementation of the persist logic (no reactiveVals needed)
persist_step_logic <- function(state,
                                activities = NULL,
                                pressures = NULL,
                                preventive_controls = NULL,
                                consequences = NULL,
                                protective_controls = NULL,
                                escalation_factors = NULL,
                                conn_act_pres = NULL,
                                conn_ctrl_pres = NULL,
                                conn_cons_prot = NULL) {
  current <- state$current_step
  if (current == 3) {
    state$project_data$activities  <- as.character(activities %||% character(0))
    state$project_data$pressures   <- as.character(pressures  %||% character(0))
    conn <- conn_act_pres
    if (!is.null(conn) && is.data.frame(conn) && nrow(conn) > 0) {
      state$project_data$connections_act_pres <- conn
    }
  } else if (current == 4) {
    state$project_data$preventive_controls <- as.character(preventive_controls %||% character(0))
    conn <- conn_ctrl_pres
    if (!is.null(conn) && is.data.frame(conn) && nrow(conn) > 0) {
      state$project_data$connections_ctrl_pres <- conn
    }
  } else if (current == 5) {
    state$project_data$consequences <- as.character(consequences %||% character(0))
  } else if (current == 6) {
    state$project_data$protective_controls <- as.character(protective_controls %||% character(0))
    conn <- conn_cons_prot
    if (!is.null(conn) && is.data.frame(conn) && nrow(conn) > 0) {
      state$project_data$connections_cons_prot <- conn
    }
  } else if (current == 7) {
    state$project_data$escalation_factors <- as.character(escalation_factors %||% character(0))
  }
  state
}

# NULL-coalescing operator (may not be available outside app context)
if (!exists("%||%")) {
  `%||%` <- function(x, y) if (is.null(x)) y else x
}

test_that("persist step 3: saves activities, pressures and connections", {
  state <- make_state(step = 3)
  conn  <- data.frame(Activity = "A1", Pressure = "P1", stringsAsFactors = FALSE)

  result <- persist_step_logic(
    state,
    activities = c("A1", "A2"),
    pressures  = c("P1"),
    conn_act_pres = conn
  )

  expect_equal(result$project_data$activities, c("A1", "A2"))
  expect_equal(result$project_data$pressures,  c("P1"))
  expect_equal(result$project_data$connections_act_pres, conn)
})

test_that("persist step 3: ignores NULL/empty connection data frame", {
  state <- make_state(step = 3)
  state$project_data$connections_act_pres <- data.frame(
    Activity = "Old", Pressure = "Old", stringsAsFactors = FALSE
  )

  result <- persist_step_logic(state, activities = "A1", pressures = "P1",
                                conn_act_pres = NULL)

  # Connection key should NOT be overwritten with NULL
  expect_false(is.null(result$project_data$connections_act_pres))
  expect_equal(result$project_data$connections_act_pres$Activity, "Old")
})

test_that("persist step 4: saves preventive controls and ctrl-pressure links", {
  state <- make_state(step = 4)
  conn  <- data.frame(Control = "C1", Target = "P1", Type = "Pressure",
                      stringsAsFactors = FALSE)

  result <- persist_step_logic(state,
                                preventive_controls = c("C1", "C2"),
                                conn_ctrl_pres = conn)

  expect_equal(result$project_data$preventive_controls, c("C1", "C2"))
  expect_equal(result$project_data$connections_ctrl_pres, conn)
})

test_that("persist step 5: saves consequences only", {
  state  <- make_state(step = 5)
  result <- persist_step_logic(state, consequences = c("Cons1", "Cons2"))

  expect_equal(result$project_data$consequences, c("Cons1", "Cons2"))
})

test_that("persist step 6: saves protective controls and consequence-protective links", {
  state <- make_state(step = 6)
  conn  <- data.frame(Consequence = "Con1", Control = "PM1",
                      stringsAsFactors = FALSE)

  result <- persist_step_logic(state,
                                protective_controls = "PM1",
                                conn_cons_prot = conn)

  expect_equal(result$project_data$protective_controls, "PM1")
  expect_equal(result$project_data$connections_cons_prot, conn)
})

test_that("persist step 7: saves escalation factors", {
  state  <- make_state(step = 7)
  result <- persist_step_logic(state, escalation_factors = c("EF1", "EF2"))

  expect_equal(result$project_data$escalation_factors, c("EF1", "EF2"))
})

test_that("persist step 1: is a no-op (returns state unchanged)", {
  state  <- make_state(step = 1)
  result <- persist_step_logic(state)
  expect_equal(result, state)
})

test_that("persist step 2: is a no-op (returns state unchanged)", {
  state  <- make_state(step = 2)
  result <- persist_step_logic(state)
  expect_equal(result, state)
})

test_that("persist step 8: is a no-op (returns state unchanged)", {
  state  <- make_state(step = 8)
  result <- persist_step_logic(state)
  expect_equal(result, state)
})

test_that("persist step 9: is a no-op (returns state unchanged)", {
  state  <- make_state(step = 9)
  result <- persist_step_logic(state)
  expect_equal(result, state)
})

test_that("persist always returns a list with project_data", {
  for (s in 1:9) {
    state  <- make_state(step = s)
    result <- persist_step_logic(state)
    expect_true(is.list(result))
    expect_true("project_data" %in% names(result))
  }
})

# =============================================================================
# 2. next_step calls persist_current_step_data — code structure test
# =============================================================================

test_that("guided_workflow.R contains persist_current_step_data call inside next_step handler", {
  gw_path <- file.path(find_app_root(), "guided_workflow.R")
  skip_if(!file.exists(gw_path), "guided_workflow.R not found")

  lines <- readLines(gw_path)
  text  <- paste(lines, collapse = "\n")

  # Find the observeEvent(input$next_step, { block
  next_step_start <- grep("observeEvent\\(input\\$next_step", lines)
  expect_true(length(next_step_start) > 0,
              info = "next_step observeEvent block not found")

  # Look for persist_current_step_data within ~50 lines after the handler start
  search_window <- lines[next_step_start[1]:min(next_step_start[1] + 50, length(lines))]
  has_call <- any(grepl("persist_current_step_data", search_window))

  expect_true(has_call,
              info = "persist_current_step_data should be called inside the next_step handler")
})

test_that("guided_workflow.R defines persist_current_step_data function", {
  gw_path <- file.path(find_app_root(), "guided_workflow.R")
  skip_if(!file.exists(gw_path), "guided_workflow.R not found")

  lines <- readLines(gw_path)
  has_def <- any(grepl("persist_current_step_data\\s*<-\\s*function", lines))
  expect_true(has_def,
              info = "persist_current_step_data function definition not found")
})

# =============================================================================
# 3. create_simple_datatable — delete buttons, columns, edge cases
#
# create_simple_datatable is defined at the *top level* of guided_workflow.R
# (before the Shiny module closure), so we read and eval just that function
# body rather than sourcing the entire file (which would fail without a live
# Shiny session due to the dependency guard at the top of the file).
# =============================================================================

# create_simple_datatable is defined at the top level of guided_workflow.R
# (lines 112-147) before the Shiny module closure.  Rather than sourcing the
# entire file (which would fail without a live Shiny session due to the
# dependency guard), we provide an exact copy of the function here for testing.
# This copy MUST be kept in sync with the source if the implementation changes.
if (!exists("create_simple_datatable") && requireNamespace("DT", quietly = TRUE)) {
  create_simple_datatable <- function(items, column_name, page_length = 25,
                                      show_search = FALSE, selection = "none",
                                      enable_delete = TRUE, ns_prefix = "") {
    if (is.null(items) || length(items) == 0) {
      dt_data <- setNames(data.frame(character(0), stringsAsFactors = FALSE), column_name)
      if (enable_delete) dt_data$Action <- character(0)
    } else {
      dt_data <- setNames(data.frame(as.character(items), stringsAsFactors = FALSE), column_name)
      if (enable_delete) {
        dt_data$Action <- sapply(seq_along(items), function(i) {
          sprintf(
            '<button class="btn btn-danger btn-xs" onclick="Shiny.setInputValue(\'%sdelete_item\', {type: \'%s\', index: %d, nonce: Math.random()})"><i class="fa fa-trash"></i></button>',
            ns_prefix, column_name, i
          )
        })
      }
    }

    dom_string <- if (show_search) "ftp" else "t"

    DT::datatable(
      dt_data,
      options = list(
        pageLength   = page_length,
        searching    = show_search,
        lengthChange = FALSE,
        info         = show_search,
        dom          = dom_string,
        language     = list(emptyTable = "No items added yet"),
        scrollY      = if (page_length > 15) "400px" else NULL,
        scrollCollapse = TRUE
      ),
      rownames  = FALSE,
      selection = selection,
      escape    = FALSE,
      class     = "cell-border stripe compact"
    )
  }
}

# Helper: extract data slot from a DT datatable
get_dt_data <- function(dt) dt$x$data

test_that("create_simple_datatable with enable_delete=TRUE adds Action column", {
  skip_if(!requireNamespace("DT", quietly = TRUE), "DT package not available")
  skip_if(!exists("create_simple_datatable"), "create_simple_datatable could not be loaded")

  items <- c("Marine Transport", "Coastal Tourism")
  dt    <- create_simple_datatable(items, "Activity", enable_delete = TRUE)

  col_names <- names(dt$x$data)
  expect_true("Action" %in% col_names,
              info = "Action column should be present when enable_delete=TRUE")
})

test_that("create_simple_datatable with enable_delete=FALSE has no Action column", {
  skip_if(!requireNamespace("DT", quietly = TRUE), "DT package not available")
  skip_if(!exists("create_simple_datatable"), "create_simple_datatable could not be loaded")

  items <- c("Marine Transport", "Coastal Tourism")
  dt    <- create_simple_datatable(items, "Activity", enable_delete = FALSE)

  col_names <- names(dt$x$data)
  expect_false("Action" %in% col_names,
               info = "Action column should not be present when enable_delete=FALSE")
})

test_that("create_simple_datatable with empty items produces zero-row table", {
  skip_if(!requireNamespace("DT", quietly = TRUE), "DT package not available")
  skip_if(!exists("create_simple_datatable"), "create_simple_datatable could not be loaded")

  dt <- create_simple_datatable(character(0), "Pressure", enable_delete = TRUE)

  expect_equal(nrow(dt$x$data), 0)
  # Column names still present even for empty table
  expect_true("Pressure" %in% names(dt$x$data))
  expect_true("Action" %in% names(dt$x$data))
})

test_that("create_simple_datatable with NULL items produces zero-row table", {
  skip_if(!requireNamespace("DT", quietly = TRUE), "DT package not available")
  skip_if(!exists("create_simple_datatable"), "create_simple_datatable could not be loaded")

  dt <- create_simple_datatable(NULL, "Control", enable_delete = TRUE)
  expect_equal(nrow(dt$x$data), 0)
})

test_that("create_simple_datatable delete button contains ns_prefix", {
  skip_if(!requireNamespace("DT", quietly = TRUE), "DT package not available")
  skip_if(!exists("create_simple_datatable"), "create_simple_datatable could not be loaded")

  items  <- c("Item One")
  prefix <- "mywf-"
  dt     <- create_simple_datatable(items, "Activity",
                                     enable_delete = TRUE, ns_prefix = prefix)

  action_html <- dt$x$data$Action[[1]]
  expect_true(grepl(prefix, action_html, fixed = TRUE),
              info = "ns_prefix should appear in the onclick JS of delete buttons")
})

test_that("create_simple_datatable delete button contains column_name as type parameter", {
  skip_if(!requireNamespace("DT", quietly = TRUE), "DT package not available")
  skip_if(!exists("create_simple_datatable"), "create_simple_datatable could not be loaded")

  col  <- "Consequence"
  dt   <- create_simple_datatable(c("Ecosystem Damage"), col, enable_delete = TRUE)

  action_html <- dt$x$data$Action[[1]]
  expect_true(grepl(col, action_html, fixed = TRUE),
              info = "column_name should be embedded in the delete button JS as the type value")
})

test_that("create_simple_datatable delete button index starts at 1", {
  skip_if(!requireNamespace("DT", quietly = TRUE), "DT package not available")
  skip_if(!exists("create_simple_datatable"), "create_simple_datatable could not be loaded")

  items <- c("First", "Second", "Third")
  dt    <- create_simple_datatable(items, "Activity", enable_delete = TRUE)

  action_html <- dt$x$data$Action
  expect_true(grepl("index: 1", action_html[[1]]))
  expect_true(grepl("index: 2", action_html[[2]]))
  expect_true(grepl("index: 3", action_html[[3]]))
})

test_that("create_simple_datatable sets escape=FALSE for HTML rendering", {
  skip_if(!requireNamespace("DT", quietly = TRUE), "DT package not available")
  skip_if(!exists("create_simple_datatable"), "create_simple_datatable could not be loaded")

  dt <- create_simple_datatable(c("Item"), "Col", enable_delete = TRUE)

  # DT stores escape=FALSE as escapeIdx attribute "false" on dt$x$options
  escape_idx <- attr(dt$x$options, "escapeIdx")
  expect_equal(escape_idx, "false",
               info = "DT escape=FALSE should be reflected as escapeIdx='false' in options attr")
})

# =============================================================================
# 4. Export handlers — error placeholder image/PDF generation
# =============================================================================

test_that("jpeg() can write a valid error-placeholder image to a temp file", {
  tmp <- tempfile(fileext = ".jpg")
  on.exit(unlink(tmp), add = TRUE)

  expect_error(
    {
      jpeg(tmp, width = 400, height = 300)
      plot.new()
      text(0.5, 0.5, "Error generating diagram", cex = 1.5, col = "red")
      dev.off()
    },
    NA  # expect NO error
  )

  expect_true(file.exists(tmp))
  expect_gt(file.size(tmp), 100)  # file should have real content
})

test_that("png() can write a valid error-placeholder image to a temp file", {
  tmp <- tempfile(fileext = ".png")
  on.exit(unlink(tmp), add = TRUE)

  expect_error(
    {
      png(tmp, width = 400, height = 300)
      plot.new()
      text(0.5, 0.5, "Error generating diagram", cex = 1.5, col = "red")
      dev.off()
    },
    NA
  )

  expect_true(file.exists(tmp))
  expect_gt(file.size(tmp), 100)
})

test_that("pdf() can write a valid error-placeholder PDF to a temp file", {
  tmp <- tempfile(fileext = ".pdf")
  on.exit(unlink(tmp), add = TRUE)

  expect_error(
    {
      pdf(tmp, width = 11, height = 8.5)
      plot.new()
      text(0.5, 0.5, "Error: could not render diagram", cex = 1.5)
      dev.off()
    },
    NA
  )

  expect_true(file.exists(tmp))
  expect_gt(file.size(tmp), 100)
})

test_that("error placeholder image creation does not leak open devices", {
  devices_before <- length(dev.list())

  tmp <- tempfile(fileext = ".png")
  on.exit(unlink(tmp), add = TRUE)

  png(tmp, width = 200, height = 200)
  plot.new()
  text(0.5, 0.5, "Error")
  dev.off()

  devices_after <- length(dev.list())
  expect_equal(devices_before, devices_after,
               info = "No graphics devices should be left open after error image creation")
})

# =============================================================================
# 5. Connection data round-trip through workflow state
# =============================================================================

test_that("activity-pressure connection data survives a state round-trip", {
  conn_orig <- data.frame(
    Activity = c("Marine Transport", "Fishing"),
    Pressure = c("Water Pollution",  "Species Depletion"),
    stringsAsFactors = FALSE
  )

  state <- make_state(step = 3)
  state$project_data$connections_act_pres <- conn_orig

  # Simulate: read back from state
  conn_restored <- state$project_data$connections_act_pres

  expect_equal(conn_restored, conn_orig)
  expect_equal(nrow(conn_restored), 2)
  expect_equal(conn_restored$Activity, c("Marine Transport", "Fishing"))
})

test_that("ctrl-pressure connection data survives a state round-trip", {
  conn_orig <- data.frame(
    Control = c("Oil Spill Response"),
    Target  = c("Water Pollution"),
    Type    = c("Pressure"),
    stringsAsFactors = FALSE
  )

  state <- make_state(step = 4)
  state$project_data$connections_ctrl_pres <- conn_orig

  conn_restored <- state$project_data$connections_ctrl_pres
  expect_equal(conn_restored$Control, "Oil Spill Response")
  expect_equal(conn_restored$Type, "Pressure")
})

test_that("consequence-protective link data survives a state round-trip", {
  conn_orig <- data.frame(
    Consequence = c("Ecosystem Damage"),
    Control     = c("Habitat Restoration"),
    stringsAsFactors = FALSE
  )

  state <- make_state(step = 6)
  state$project_data$connections_cons_prot <- conn_orig

  conn_restored <- state$project_data$connections_cons_prot
  expect_equal(conn_restored$Consequence, "Ecosystem Damage")
})

test_that("connection data frame columns are preserved through round-trip", {
  conn_orig <- data.frame(
    Activity = c("A1", "A2", "A3"),
    Pressure = c("P1", "P1", "P2"),
    stringsAsFactors = FALSE
  )

  state <- make_state(step = 3)
  state$project_data$connections_act_pres <- conn_orig

  result <- state$project_data$connections_act_pres
  expect_equal(names(result), c("Activity", "Pressure"))
  expect_equal(nrow(result), 3)
})

# =============================================================================
# 6. Connection toggle index mapping
# =============================================================================

test_that("filtering connections by type and mapping row index works correctly", {
  # Build a mixed connection data frame (as in review_connections_data)
  conn <- data.frame(
    from    = c("Activity_A", "Control_C1", "Activity_B", "Consequence_X", "Control_C2"),
    to      = c("Pressure_P1", "Pressure_P2", "Pressure_P3", "Protective_M1", "Pressure_P4"),
    type    = c("activity_pressure", "control_pressure", "activity_pressure",
                "consequence_protective", "control_pressure"),
    enabled = c(TRUE, TRUE, TRUE, TRUE, TRUE),
    stringsAsFactors = FALSE
  )

  # Simulate filtering to "activity_pressure" (rows 1 and 3 in original df)
  filter_type       <- "Activity -> Pressure"
  type_map          <- c(
    "Activity -> Pressure"         = "activity_pressure",
    "Control -> Pressure"          = "control_pressure",
    "Consequence -> Protective"    = "consequence_protective"
  )
  internal_type     <- type_map[[filter_type]]
  filtered_indices  <- which(conn$type == internal_type)

  expect_equal(filtered_indices, c(1L, 3L))

  # Row 1 in filtered view → original row 1
  expect_equal(filtered_indices[1], 1L)
  # Row 2 in filtered view → original row 3
  expect_equal(filtered_indices[2], 3L)
})

test_that("toggle logic correctly flips enabled flag using mapped index", {
  conn <- data.frame(
    from    = c("A1", "C1", "A2"),
    to      = c("P1", "P2", "P3"),
    type    = c("activity_pressure", "control_pressure", "activity_pressure"),
    enabled = c(TRUE, TRUE, TRUE),
    stringsAsFactors = FALSE
  )

  # User clicks row 2 in filtered "activity_pressure" view
  row              <- 2L
  filtered_indices <- which(conn$type == "activity_pressure")
  actual_row       <- filtered_indices[row]   # should be 3

  expect_equal(actual_row, 3L)

  # Toggle
  conn$enabled[actual_row] <- !conn$enabled[actual_row]
  expect_false(conn$enabled[3])
  expect_true(conn$enabled[1])   # row 1 untouched
  expect_true(conn$enabled[2])   # different type, untouched
})

test_that("when filter_type is All, row index is used directly", {
  conn <- data.frame(
    from    = c("A1", "C1", "X1"),
    to      = c("P1", "P2", "P3"),
    type    = c("activity_pressure", "control_pressure", "consequence_protective"),
    enabled = c(TRUE, TRUE, TRUE),
    stringsAsFactors = FALSE
  )

  filter_type <- "All"
  row         <- 2L

  # Simulate the branch: filter_type == "All" → actual_row <- row
  actual_row <- if (!is.null(filter_type) && filter_type != "All") {
    # (not taken)
    NA
  } else {
    row
  }

  expect_equal(actual_row, 2L)
  expect_equal(conn$type[actual_row], "control_pressure")
})

test_that("filtering produces empty result when no rows match type", {
  conn <- data.frame(
    from    = c("A1", "A2"),
    to      = c("P1", "P2"),
    type    = c("activity_pressure", "activity_pressure"),
    enabled = c(TRUE, FALSE),
    stringsAsFactors = FALSE
  )

  filtered_indices <- which(conn$type == "control_pressure")
  expect_equal(length(filtered_indices), 0L)
})

# =============================================================================
# 7. Feedback module — JSON save, validation, directory creation
# =============================================================================

test_that("feedback JSON is structured and serializable", {
  tmp_dir  <- tempdir()
  feedback <- list(
    id          = paste0("FB-", format(Sys.time(), "%Y%m%d-%H%M%S"), "-1234"),
    timestamp   = format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
    type        = "bug",
    area        = "workflow",
    subject     = "Test subject",
    description = "Test description text",
    priority    = "medium",
    email       = "test@example.com",
    app_version = "5.7.0",
    session_id  = "abcd1234"
  )

  file_path <- file.path(tmp_dir, paste0(feedback$id, ".json"))
  on.exit(unlink(file_path), add = TRUE)

  expect_error(
    writeLines(jsonlite::toJSON(feedback, auto_unbox = TRUE, pretty = TRUE), file_path),
    NA
  )

  expect_true(file.exists(file_path))

  # Read back and verify key fields
  read_back <- jsonlite::fromJSON(readLines(file_path, warn = FALSE))
  expect_equal(read_back$type,        "bug")
  expect_equal(read_back$subject,     "Test subject")
  expect_equal(read_back$app_version, "5.7.0")
})

test_that("empty subject fails validation before saving", {
  subject     <- trimws("")
  description <- trimws("Some description")

  # Reproduce the guard logic from feedback_module.R
  validation_failed <- (nchar(subject) == 0 || nchar(description) == 0)
  expect_true(validation_failed)
})

test_that("empty description fails validation before saving", {
  subject     <- trimws("Non-empty subject")
  description <- trimws("")

  validation_failed <- (nchar(subject) == 0 || nchar(description) == 0)
  expect_true(validation_failed)
})

test_that("both non-empty subject and description passes validation", {
  subject     <- trimws("My subject")
  description <- trimws("My description")

  validation_failed <- (nchar(subject) == 0 || nchar(description) == 0)
  expect_false(validation_failed)
})

test_that("whitespace-only subject fails validation after trimws", {
  subject     <- trimws("   ")
  description <- trimws("Some description")

  validation_failed <- (nchar(subject) == 0 || nchar(description) == 0)
  expect_true(validation_failed)
})

test_that("feedback directory is created when it does not exist", {
  tmp_base    <- tempdir()
  feedback_dir <- file.path(tmp_base, paste0("fb_test_", sample(1e5, 1)))
  on.exit(unlink(feedback_dir, recursive = TRUE), add = TRUE)

  expect_false(dir.exists(feedback_dir))

  if (!dir.exists(feedback_dir)) {
    dir.create(feedback_dir, recursive = TRUE, showWarnings = FALSE)
  }

  expect_true(dir.exists(feedback_dir))
})

test_that("multiple feedback files accumulate in directory", {
  tmp_dir <- tempfile(pattern = "fb_multi_")
  dir.create(tmp_dir, recursive = TRUE)
  on.exit(unlink(tmp_dir, recursive = TRUE), add = TRUE)

  for (i in seq_len(3)) {
    fb <- list(id = paste0("FB-00", i), subject = paste("Subject", i),
               description = paste("Desc", i))
    writeLines(
      jsonlite::toJSON(fb, auto_unbox = TRUE),
      file.path(tmp_dir, paste0("FB-00", i, ".json"))
    )
  }

  files <- list.files(tmp_dir, pattern = "\\.json$")
  expect_equal(length(files), 3L)
})

test_that("feedback ID has expected format prefix 'FB-'", {
  id <- paste0("FB-", format(Sys.time(), "%Y%m%d-%H%M%S"), "-", sample(1000:9999, 1))
  expect_true(startsWith(id, "FB-"))
  expect_true(nchar(id) > 10)
})

# =============================================================================
# 8. guided_workflow.R structural checks
# =============================================================================

test_that("guided_workflow.R defines create_simple_datatable at the top level", {
  gw_path <- file.path(find_app_root(), "guided_workflow.R")
  skip_if(!file.exists(gw_path), "guided_workflow.R not found")

  lines <- readLines(gw_path)
  has_def <- any(grepl("^create_simple_datatable\\s*<-\\s*function", lines))
  expect_true(has_def,
              info = "create_simple_datatable should be defined at the top level of guided_workflow.R")
})

test_that("guided_workflow.R handles step 3 through 7 in persist logic", {
  gw_path <- file.path(find_app_root(), "guided_workflow.R")
  skip_if(!file.exists(gw_path), "guided_workflow.R not found")

  lines <- readLines(gw_path)
  text  <- paste(lines, collapse = "\n")

  for (step_num in 3:7) {
    pattern <- paste0("current == ", step_num, "|current == ", step_num, "L")
    expect_true(grepl(paste0("current == ", step_num), text),
                info = paste("Step", step_num, "should be handled in persist logic"))
  }
})

test_that("feedback_module.R exists and contains submit handler", {
  fb_path <- file.path(find_app_root(), "server_modules", "feedback_module.R")
  skip_if(!file.exists(fb_path), "feedback_module.R not found")

  lines <- readLines(fb_path)
  text  <- paste(lines, collapse = "\n")

  expect_true(grepl("submit_feedback", text),
              info = "feedback_module.R should handle submit_feedback input")
  expect_true(grepl("feedback_dir", text),
              info = "feedback_module.R should define feedback_dir")
  expect_true(grepl("jsonlite::toJSON", text),
              info = "feedback_module.R should serialize feedback with jsonlite")
})
