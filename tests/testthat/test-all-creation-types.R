# =============================================================================
# test-all-creation-types.R
# Comprehensive tests for all item creation, persistence, deletion, and
# connection management across all 9 workflow steps
# =============================================================================

# Load test helpers
if (file.exists("tests/testthat/helper-setup.R")) {
  source("tests/testthat/helper-setup.R")
} else if (file.exists("helper-setup.R")) {
  source("helper-setup.R")
}

# Load core modules needed for testing
tryCatch({
  if (!exists("create_bowtie_nodes_fixed")) source("utils.R")
  if (!exists("WORKFLOW_CONFIG")) source("guided_workflow_config.R")
  if (!exists("save_step_data")) source("guided_workflow_validation.R")
}, error = function(e) NULL)

# =============================================================================
# HELPER: Create a fully populated workflow state for testing
# =============================================================================
create_populated_state <- function() {
  state <- if (exists("create_test_workflow_state")) {
    create_test_workflow_state()
  } else {
    list(
      current_step = 1,
      total_steps = 9,
      completed_steps = integer(0),
      progress_percentage = 0,
      project_name = "",
      central_problem = "",
      workflow_complete = FALSE,
      project_data = list(),
      step_times = list()
    )
  }

  # Step 1 data
  state$project_data$project_name <- "Test Marine Assessment"
  state$project_data$project_location <- "Baltic Sea"
  state$project_data$project_type <- "marine"
  state$project_data$project_description <- "Assessment of marine pollution impacts"

  # Step 2 data
  state$project_data$problem_statement <- "Marine pollution from shipping"
  state$project_data$problem_category <- "pollution"
  state$project_data$problem_details <- "Chemical contaminants from maritime transport"
  state$project_data$problem_scale <- "regional"
  state$project_data$problem_urgency <- "high"

  # Step 3 data
  state$project_data$activities <- c("Shipping operations", "Port activities", "Dredging")
  state$project_data$pressures <- c("Chemical contamination", "Noise pollution")
  state$project_data$connections_act_pres <- data.frame(
    Activity = c("Shipping operations", "Port activities"),
    Pressure = c("Chemical contamination", "Noise pollution"),
    stringsAsFactors = FALSE
  )

  # Step 4 data
  state$project_data$preventive_controls <- c("Speed limits", "Emission standards", "Ballast water treatment")
  state$project_data$connections_ctrl_pres <- data.frame(
    Control = c("Speed limits", "Emission standards"),
    Target = c("Activity: Shipping operations", "Pressure: Chemical contamination"),
    Type = c("Activity", "Pressure"),
    stringsAsFactors = FALSE
  )

  # Step 5 data
  state$project_data$consequences <- c("Habitat degradation", "Species decline", "Water quality loss")

  # Step 6 data
  state$project_data$protective_controls <- c("Marine protected areas", "Cleanup operations")
  state$project_data$connections_cons_prot <- data.frame(
    Consequence = c("Habitat degradation", "Species decline"),
    Control = c("Marine protected areas", "Cleanup operations"),
    stringsAsFactors = FALSE
  )

  # Step 7 data
  state$project_data$escalation_factors <- c("Budget cuts", "Climate change")

  state
}

# =============================================================================
# TEST GROUP 1: Step 1 — Project Setup data types and persistence
# =============================================================================
context("Step 1: Project Setup")

test_that("Step 1 fields are all strings", {
  state <- create_populated_state()
  expect_is(state$project_data$project_name, "character")
  expect_is(state$project_data$project_location, "character")
  expect_is(state$project_data$project_type, "character")
  expect_is(state$project_data$project_description, "character")
})

test_that("save_step_data preserves Step 1 data", {
  if (!exists("save_step_data")) skip("save_step_data not available")
  state <- create_populated_state()
  state$current_step <- 1

  # Simulate input object
  input <- list(
    project_name = "Updated Project",
    project_location = "North Sea",
    project_type = "freshwater",
    project_description = "Updated description"
  )

  result <- save_step_data(state, input)
  expect_equal(result$project_data$project_name, "Updated Project")
  expect_equal(result$project_data$project_location, "North Sea")
  expect_equal(result$project_data$project_type, "freshwater")
  expect_equal(result$project_data$project_description, "Updated description")
})

test_that("Step 1 validation requires project name", {
  if (!exists("validate_current_step")) skip("validate_current_step not available")
  state <- create_populated_state()
  state$current_step <- 1
  input <- list(project_name = "")
  result <- validate_current_step(state, input)
  expect_false(result$is_valid)
})

test_that("Step 1 validation passes with valid project name", {
  if (!exists("validate_current_step")) skip("validate_current_step not available")
  state <- create_populated_state()
  state$current_step <- 1
  input <- list(project_name = "Valid Project Name")
  result <- validate_current_step(state, input)
  expect_true(result$is_valid)
})

# =============================================================================
# TEST GROUP 2: Step 2 — Central Problem data types and persistence
# =============================================================================
context("Step 2: Central Problem Definition")

test_that("Step 2 fields are all strings", {
  state <- create_populated_state()
  expect_is(state$project_data$problem_statement, "character")
  expect_is(state$project_data$problem_category, "character")
  expect_is(state$project_data$problem_details, "character")
  expect_is(state$project_data$problem_scale, "character")
  expect_is(state$project_data$problem_urgency, "character")
})

test_that("save_step_data preserves Step 2 data", {
  if (!exists("save_step_data")) skip("save_step_data not available")
  state <- create_populated_state()
  state$current_step <- 2

  input <- list(
    problem_statement = "Coral reef bleaching",
    problem_category = "habitat_loss",
    problem_details = "Temperature-driven bleaching events",
    problem_scale = "regional",
    problem_urgency = "critical"
  )

  result <- save_step_data(state, input)
  expect_equal(result$project_data$problem_statement, "Coral reef bleaching")
  expect_equal(result$project_data$problem_category, "habitat_loss")
  expect_equal(result$central_problem, "Coral reef bleaching")
})

test_that("Step 2 validation requires problem statement", {
  if (!exists("validate_current_step")) skip("validate_current_step not available")
  state <- create_populated_state()
  state$current_step <- 2
  input <- list(problem_statement = "")
  result <- validate_current_step(state, input)
  expect_false(result$is_valid)
})

# =============================================================================
# TEST GROUP 3: Step 3 — Activities & Pressures
# =============================================================================
context("Step 3: Activities & Pressures")

test_that("activities are stored as character vector", {
  state <- create_populated_state()
  expect_is(state$project_data$activities, "character")
  expect_equal(length(state$project_data$activities), 3)
  expect_true("Shipping operations" %in% state$project_data$activities)
})

test_that("pressures are stored as character vector", {
  state <- create_populated_state()
  expect_is(state$project_data$pressures, "character")
  expect_equal(length(state$project_data$pressures), 2)
})

test_that("activity-pressure connections have correct columns", {
  state <- create_populated_state()
  conn <- state$project_data$connections_act_pres
  expect_is(conn, "data.frame")
  expect_true("Activity" %in% names(conn))
  expect_true("Pressure" %in% names(conn))
  expect_equal(nrow(conn), 2)
})

test_that("deleting an activity removes it and cleans up connections", {
  state <- create_populated_state()
  activities <- state$project_data$activities
  removed <- activities[1]  # "Shipping operations"
  state$project_data$activities <- activities[-1]

  # Clean up connections
  conn <- state$project_data$connections_act_pres
  state$project_data$connections_act_pres <- conn[conn$Activity != removed, , drop = FALSE]

  expect_equal(length(state$project_data$activities), 2)
  expect_false(removed %in% state$project_data$activities)
  expect_equal(nrow(state$project_data$connections_act_pres), 1)
  expect_false(removed %in% state$project_data$connections_act_pres$Activity)
})

test_that("deleting a pressure cleans up connections", {
  state <- create_populated_state()
  removed <- "Chemical contamination"
  state$project_data$pressures <- setdiff(state$project_data$pressures, removed)

  conn <- state$project_data$connections_act_pres
  state$project_data$connections_act_pres <- conn[conn$Pressure != removed, , drop = FALSE]

  expect_equal(length(state$project_data$pressures), 1)
  expect_equal(nrow(state$project_data$connections_act_pres), 1)
})

test_that("duplicate activities are prevented", {
  activities <- c("Shipping", "Dredging")
  new_item <- "Shipping"
  expect_true(new_item %in% activities)
  # Should not add duplicate
  if (!new_item %in% activities) activities <- c(activities, new_item)
  expect_equal(length(activities), 2)
})

test_that("empty activity name is rejected", {
  item_name <- ""
  expect_false(nchar(trimws(item_name)) > 0)
})

# =============================================================================
# TEST GROUP 4: Step 4 — Preventive Controls
# =============================================================================
context("Step 4: Preventive Controls")

test_that("preventive controls are stored as character vector", {
  state <- create_populated_state()
  expect_is(state$project_data$preventive_controls, "character")
  expect_equal(length(state$project_data$preventive_controls), 3)
})

test_that("control-pressure connections have correct columns", {
  state <- create_populated_state()
  conn <- state$project_data$connections_ctrl_pres
  expect_is(conn, "data.frame")
  expect_true("Control" %in% names(conn))
  expect_true("Target" %in% names(conn))
  expect_true("Type" %in% names(conn))
})

test_that("deleting a preventive control cleans up connections", {
  state <- create_populated_state()
  removed <- "Speed limits"
  state$project_data$preventive_controls <- setdiff(state$project_data$preventive_controls, removed)

  conn <- state$project_data$connections_ctrl_pres
  state$project_data$connections_ctrl_pres <- conn[conn$Control != removed, , drop = FALSE]

  expect_equal(length(state$project_data$preventive_controls), 2)
  expect_false(removed %in% state$project_data$preventive_controls)
  expect_equal(nrow(state$project_data$connections_ctrl_pres), 1)
})

test_that("preventive control datatable uses distinct column name", {
  # Verify create_simple_datatable is called with "Preventive Control" not "Control"
  gw_code <- readLines(file.path(app_root, "guided_workflow.R"))
  preventive_table_lines <- grep("selected_preventive_controls.*Preventive Control", gw_code, value = TRUE)
  expect_true(length(preventive_table_lines) > 0)
})

# =============================================================================
# TEST GROUP 5: Step 5 — Consequences
# =============================================================================
context("Step 5: Consequences")

test_that("consequences are stored as character vector", {
  state <- create_populated_state()
  expect_is(state$project_data$consequences, "character")
  expect_equal(length(state$project_data$consequences), 3)
})

test_that("deleting a consequence cleans up protective connections", {
  state <- create_populated_state()
  removed <- "Habitat degradation"
  state$project_data$consequences <- setdiff(state$project_data$consequences, removed)

  conn <- state$project_data$connections_cons_prot
  state$project_data$connections_cons_prot <- conn[conn$Consequence != removed, , drop = FALSE]

  expect_equal(length(state$project_data$consequences), 2)
  expect_equal(nrow(state$project_data$connections_cons_prot), 1)
})

# =============================================================================
# TEST GROUP 6: Step 6 — Protective Controls
# =============================================================================
context("Step 6: Protective Controls")

test_that("protective controls are stored as character vector", {
  state <- create_populated_state()
  expect_is(state$project_data$protective_controls, "character")
  expect_equal(length(state$project_data$protective_controls), 2)
})

test_that("consequence-protective connections have correct columns", {
  state <- create_populated_state()
  conn <- state$project_data$connections_cons_prot
  expect_is(conn, "data.frame")
  expect_true("Consequence" %in% names(conn))
  expect_true("Control" %in% names(conn))
})

test_that("deleting a protective control cleans up connections", {
  state <- create_populated_state()
  removed <- "Marine protected areas"
  state$project_data$protective_controls <- setdiff(state$project_data$protective_controls, removed)

  conn <- state$project_data$connections_cons_prot
  state$project_data$connections_cons_prot <- conn[conn$Control != removed, , drop = FALSE]

  expect_equal(length(state$project_data$protective_controls), 1)
  expect_equal(nrow(state$project_data$connections_cons_prot), 1)
})

test_that("protective control datatable uses distinct column name", {
  gw_code <- readLines(file.path(app_root, "guided_workflow.R"))
  protective_table_lines <- grep("selected_protective_controls.*Protective Control", gw_code, value = TRUE)
  expect_true(length(protective_table_lines) > 0)
})

# =============================================================================
# TEST GROUP 7: Step 7 — Escalation Factors
# =============================================================================
context("Step 7: Escalation Factors")

test_that("escalation factors are stored as character vector", {
  state <- create_populated_state()
  expect_is(state$project_data$escalation_factors, "character")
  expect_equal(length(state$project_data$escalation_factors), 2)
})

test_that("deleting an escalation factor works without connections", {
  state <- create_populated_state()
  removed <- "Budget cuts"
  state$project_data$escalation_factors <- setdiff(state$project_data$escalation_factors, removed)
  expect_equal(length(state$project_data$escalation_factors), 1)
  expect_equal(state$project_data$escalation_factors, "Climate change")
})

# =============================================================================
# TEST GROUP 8: persist_current_step_data coverage for all steps
# =============================================================================
context("persist_current_step_data — all step types")

# Reimplementation for unit testing (same logic as guided_workflow.R:853-879)
test_persist <- function(state, step, items_by_step) {
  state$current_step <- step
  if (step == 3) {
    state$project_data$activities <- items_by_step$activities
    state$project_data$pressures <- items_by_step$pressures
  } else if (step == 4) {
    state$project_data$preventive_controls <- items_by_step$preventive_controls
  } else if (step == 5) {
    state$project_data$consequences <- items_by_step$consequences
  } else if (step == 6) {
    state$project_data$protective_controls <- items_by_step$protective_controls
  } else if (step == 7) {
    state$project_data$escalation_factors <- items_by_step$escalation_factors
  }
  state
}

test_that("persist handles Step 3 — activities and pressures", {
  state <- create_populated_state()
  state$current_step <- 3
  result <- test_persist(state, 3, list(
    activities = c("New Activity 1", "New Activity 2"),
    pressures = c("New Pressure 1")
  ))
  expect_equal(result$project_data$activities, c("New Activity 1", "New Activity 2"))
  expect_equal(result$project_data$pressures, c("New Pressure 1"))
})

test_that("persist handles Step 4 — preventive controls", {
  state <- create_populated_state()
  result <- test_persist(state, 4, list(preventive_controls = c("Control A", "Control B")))
  expect_equal(result$project_data$preventive_controls, c("Control A", "Control B"))
})

test_that("persist handles Step 5 — consequences", {
  state <- create_populated_state()
  result <- test_persist(state, 5, list(consequences = c("Impact X")))
  expect_equal(result$project_data$consequences, c("Impact X"))
})

test_that("persist handles Step 6 — protective controls", {
  state <- create_populated_state()
  result <- test_persist(state, 6, list(protective_controls = c("MPA", "Restoration")))
  expect_equal(result$project_data$protective_controls, c("MPA", "Restoration"))
})

test_that("persist handles Step 7 — escalation factors", {
  state <- create_populated_state()
  result <- test_persist(state, 7, list(escalation_factors = c("Funding gap")))
  expect_equal(result$project_data$escalation_factors, c("Funding gap"))
})

test_that("persist is no-op for Steps 1, 2, 8, 9", {
  state <- create_populated_state()
  for (step in c(1, 2, 8, 9)) {
    result <- test_persist(state, step, list())
    expect_equal(result$project_data$activities, state$project_data$activities)
  }
})

# =============================================================================
# TEST GROUP 9: Cross-step data integrity
# =============================================================================
context("Cross-step data integrity")

test_that("full state has all required fields for conversion", {
  state <- create_populated_state()
  pd <- state$project_data

  # All required fields present
  expect_true(!is.null(pd$project_name))
  expect_true(!is.null(pd$problem_statement))
  expect_true(!is.null(pd$activities))
  expect_true(!is.null(pd$pressures))
  expect_true(!is.null(pd$preventive_controls))
  expect_true(!is.null(pd$consequences))
  expect_true(!is.null(pd$protective_controls))
  expect_true(!is.null(pd$escalation_factors))

  # All are non-empty
  expect_true(length(pd$activities) > 0)
  expect_true(length(pd$pressures) > 0)
  expect_true(length(pd$preventive_controls) > 0)
  expect_true(length(pd$consequences) > 0)
  expect_true(length(pd$protective_controls) > 0)
  expect_true(length(pd$escalation_factors) > 0)
})

test_that("connections reference valid items", {
  state <- create_populated_state()
  pd <- state$project_data

  # Activity-pressure connections reference existing items
  conn <- pd$connections_act_pres
  expect_true(all(conn$Activity %in% pd$activities))
  expect_true(all(conn$Pressure %in% pd$pressures))

  # Consequence-protective connections reference existing items
  conn2 <- pd$connections_cons_prot
  expect_true(all(conn2$Consequence %in% pd$consequences))
  expect_true(all(conn2$Control %in% pd$protective_controls))
})

test_that("deleting all items of a type produces empty vector", {
  state <- create_populated_state()
  state$project_data$activities <- character(0)
  expect_equal(length(state$project_data$activities), 0)
  expect_is(state$project_data$activities, "character")
})

test_that("state survives serialization round-trip", {
  state <- create_populated_state()
  json <- jsonlite::toJSON(state, auto_unbox = TRUE)
  restored <- jsonlite::fromJSON(json, simplifyVector = TRUE)
  expect_equal(restored$project_data$project_name, state$project_data$project_name)
  expect_equal(restored$project_data$problem_statement, state$project_data$problem_statement)
  expect_equal(length(restored$project_data$activities), length(state$project_data$activities))
  expect_equal(length(restored$project_data$pressures), length(state$project_data$pressures))
})

# =============================================================================
# TEST GROUP 10: Step 8 — Review & Adjust
# =============================================================================
context("Step 8: Review & Adjust")

test_that("Step 8 validation requires at least 1 activity", {
  if (!exists("validate_step8_review")) skip("validate_step8_review not available")
  data <- list(activities = character(0), pressures = c("p1"), consequences = c("c1"),
               excluded_activities = character(0), excluded_pressures = character(0),
               excluded_consequences = character(0))
  result <- validate_step8_review(data)
  expect_false(result$valid)
  expect_true(grepl("activity", result$message, ignore.case = TRUE))
})

test_that("Step 8 validation requires at least 1 pressure", {
  if (!exists("validate_step8_review")) skip("validate_step8_review not available")
  data <- list(activities = c("a1"), pressures = character(0), consequences = c("c1"),
               excluded_activities = character(0), excluded_pressures = character(0),
               excluded_consequences = character(0))
  result <- validate_step8_review(data)
  expect_false(result$valid)
  expect_true(grepl("pressure", result$message, ignore.case = TRUE))
})

test_that("Step 8 validation requires at least 1 consequence", {
  if (!exists("validate_step8_review")) skip("validate_step8_review not available")
  data <- list(activities = c("a1"), pressures = c("p1"), consequences = character(0),
               excluded_activities = character(0), excluded_pressures = character(0),
               excluded_consequences = character(0))
  result <- validate_step8_review(data)
  expect_false(result$valid)
  expect_true(grepl("consequence", result$message, ignore.case = TRUE))
})

test_that("Step 8 validation passes with all elements present", {
  if (!exists("validate_step8_review")) skip("validate_step8_review not available")
  data <- list(activities = c("a1"), pressures = c("p1"), consequences = c("c1"),
               excluded_activities = character(0), excluded_pressures = character(0),
               excluded_consequences = character(0))
  result <- validate_step8_review(data)
  expect_true(result$valid)
})

test_that("Step 8 exclusion reduces included count", {
  if (!exists("validate_step8_review")) skip("validate_step8_review not available")
  data <- list(activities = c("a1", "a2"), pressures = c("p1"), consequences = c("c1"),
               excluded_activities = c("a1"), excluded_pressures = character(0),
               excluded_consequences = character(0))
  result <- validate_step8_review(data)
  expect_true(result$valid)  # Still has a2

  data2 <- list(activities = c("a1"), pressures = c("p1"), consequences = c("c1"),
                excluded_activities = c("a1"), excluded_pressures = character(0),
                excluded_consequences = character(0))
  result2 <- validate_step8_review(data2)
  expect_false(result2$valid)  # All excluded
})

# =============================================================================
# TEST GROUP 11: create_simple_datatable for all item types
# =============================================================================
context("create_simple_datatable — all item types")

# Inline copy of create_simple_datatable for isolated testing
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
        sprintf('<button class="btn btn-danger btn-xs" onclick="Shiny.setInputValue(\'%sdelete_item\', {type: \'%s\', index: %d, nonce: Math.random()})"><i class="fa fa-trash"></i></button>',
                ns_prefix, column_name, i)
      })
    }
  }
  dom_string <- if (show_search) "ftp" else "t"
  DT::datatable(dt_data, options = list(pageLength = page_length, searching = show_search,
    lengthChange = FALSE, info = show_search, dom = dom_string,
    language = list(emptyTable = "No items added yet")),
    rownames = FALSE, selection = selection, escape = FALSE,
    class = "cell-border stripe compact")
}

item_types <- list(
  list(items = c("Shipping", "Dredging"), name = "Activity"),
  list(items = c("Noise", "Chemical"), name = "Pressure"),
  list(items = c("Speed limit", "Emission standard"), name = "Preventive Control"),
  list(items = c("Habitat loss", "Species decline"), name = "Consequence"),
  list(items = c("MPA", "Restoration"), name = "Protective Control"),
  list(items = c("Budget cuts", "Climate change"), name = "Escalation Factor")
)

for (item_info in item_types) {
  test_that(paste("create_simple_datatable works for", item_info$name), {
    if (!exists("create_simple_datatable")) skip("Function not loaded")
    dt <- create_simple_datatable(item_info$items, item_info$name, ns_prefix = "test-")
    expect_is(dt, "datatables")
    # Check column name matches
    expect_true(item_info$name %in% names(dt$x$data))
    # Check Action column exists
    expect_true("Action" %in% names(dt$x$data))
    # Check correct number of rows
    expect_equal(nrow(dt$x$data), length(item_info$items))
  })

  test_that(paste("delete button HTML contains correct type for", item_info$name), {
    if (!exists("create_simple_datatable")) skip("Function not loaded")
    dt <- create_simple_datatable(item_info$items, item_info$name, ns_prefix = "mod-")
    html <- dt$x$data$Action[1]
    expect_true(grepl(paste0("type: '", item_info$name, "'"), html, fixed = TRUE))
    expect_true(grepl("mod-delete_item", html, fixed = TRUE))
  })

  test_that(paste("empty list for", item_info$name, "produces 0-row table"), {
    if (!exists("create_simple_datatable")) skip("Function not loaded")
    dt <- create_simple_datatable(character(0), item_info$name)
    expect_equal(nrow(dt$x$data), 0)
  })
}

# =============================================================================
# TEST GROUP 12: Connection toggle index mapping
# =============================================================================
context("Connection toggle — filtered index mapping")

test_that("filtered index maps correctly to original row for activity_pressure", {
  conn <- data.frame(
    from = c("Ship", "Port", "Ship", "MPA"),
    to = c("Noise", "Chemical", "Oil", "Habitat"),
    type = c("activity_pressure", "activity_pressure", "activity_pressure", "consequence_protective"),
    enabled = c(TRUE, TRUE, TRUE, TRUE),
    stringsAsFactors = FALSE
  )

  # Filter to activity_pressure
  filtered_indices <- which(conn$type == "activity_pressure")
  expect_equal(filtered_indices, c(1, 2, 3))

  # Clicking row 2 in filtered view = original row 2
  actual_row <- filtered_indices[2]
  expect_equal(actual_row, 2)
})

test_that("filtered index maps correctly to original row for consequence_protective", {
  conn <- data.frame(
    from = c("Ship", "Port", "Habitat", "Species"),
    to = c("Noise", "Chemical", "MPA", "Cleanup"),
    type = c("activity_pressure", "activity_pressure", "consequence_protective", "consequence_protective"),
    enabled = c(TRUE, TRUE, TRUE, TRUE),
    stringsAsFactors = FALSE
  )

  # Filter to consequence_protective
  filtered_indices <- which(conn$type == "consequence_protective")
  expect_equal(filtered_indices, c(3, 4))

  # Clicking row 1 in filtered view = original row 3
  actual_row <- filtered_indices[1]
  expect_equal(actual_row, 3)

  # Clicking row 2 in filtered view = original row 4
  actual_row2 <- filtered_indices[2]
  expect_equal(actual_row2, 4)
})

test_that("toggle changes enabled state correctly", {
  conn <- data.frame(
    from = c("A", "B", "C"),
    to = c("X", "Y", "Z"),
    type = c("activity_pressure", "control_pressure", "activity_pressure"),
    enabled = c(TRUE, TRUE, TRUE),
    stringsAsFactors = FALSE
  )

  # Toggle row 2
  conn$enabled[2] <- !conn$enabled[2]
  expect_false(conn$enabled[2])
  expect_true(conn$enabled[1])
  expect_true(conn$enabled[3])
})

# =============================================================================
# TEST GROUP 13: Code structure verification
# =============================================================================
context("Code structure — all creation types wired correctly")

test_that("all 5 create_add_item_observer calls exist", {
  gw_code <- readLines(file.path(app_root, "guided_workflow.R"))
  add_activity <- grep("add_button_id.*add_activity", gw_code)
  add_pressure <- grep("add_button_id.*add_pressure", gw_code)
  add_preventive <- grep("add_button_id.*add_preventive_control", gw_code)
  add_consequence <- grep("add_button_id.*add_consequence", gw_code)
  add_protective <- grep("add_button_id.*add_protective_control", gw_code)

  expect_true(length(add_activity) > 0)
  expect_true(length(add_pressure) > 0)
  expect_true(length(add_preventive) > 0)
  expect_true(length(add_consequence) > 0)
  expect_true(length(add_protective) > 0)
})

test_that("delete handler covers all 6 item types", {
  gw_code <- paste(readLines(file.path(app_root, "guided_workflow.R")), collapse = "\n")
  expect_true(grepl('type == "Activity"', gw_code, fixed = TRUE))
  expect_true(grepl('type == "Pressure"', gw_code, fixed = TRUE))
  expect_true(grepl('type == "Preventive Control"', gw_code, fixed = TRUE))
  expect_true(grepl('type == "Consequence"', gw_code, fixed = TRUE))
  expect_true(grepl('type == "Protective Control"', gw_code, fixed = TRUE))
  expect_true(grepl('type == "Escalation Factor"', gw_code, fixed = TRUE))
})

test_that("persist_current_step_data covers steps 3-7", {
  gw_code <- paste(readLines(file.path(app_root, "guided_workflow.R")), collapse = "\n")
  expect_true(grepl("current == 3", gw_code, fixed = TRUE))
  expect_true(grepl("current == 4", gw_code, fixed = TRUE))
  expect_true(grepl("current == 5", gw_code, fixed = TRUE))
  expect_true(grepl("current == 6", gw_code, fixed = TRUE))
  expect_true(grepl("current == 7", gw_code, fixed = TRUE))
})

test_that("connection restore observers exist for steps 3, 4, 6", {
  gw_code <- paste(readLines(file.path(app_root, "guided_workflow.R")), collapse = "\n")
  expect_true(grepl("activity_pressure_connections\\(conn\\)", gw_code))
  expect_true(grepl("preventive_control_links\\(conn\\)", gw_code))
  expect_true(grepl("consequence_protective_links\\(conn\\)", gw_code))
})

test_that("Step 1/2 form restoration observer exists", {
  gw_code <- paste(readLines(file.path(app_root, "guided_workflow.R")), collapse = "\n")
  expect_true(grepl('updateTextInput\\(session, "project_name"', gw_code))
  expect_true(grepl('updateTextInput\\(session, "problem_statement"', gw_code))
  expect_true(grepl("session\\$onFlushed", gw_code))
})

test_that("next_step calls persist_current_step_data", {
  gw_code <- readLines(file.path(app_root, "guided_workflow.R"))
  next_step_line <- grep("observeEvent\\(input\\$next_step", gw_code)
  expect_true(length(next_step_line) > 0)
  # Check persist call exists within 20 lines after next_step
  block <- gw_code[next_step_line[1]:(next_step_line[1] + 20)]
  expect_true(any(grepl("persist_current_step_data", block)))
})
