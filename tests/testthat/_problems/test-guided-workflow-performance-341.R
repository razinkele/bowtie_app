# Extracted from test-guided-workflow-performance.R:341

# prequel ----------------------------------------------------------------------
library(testthat)
library(shiny)
library(microbenchmark)

# test -------------------------------------------------------------------------
skip_on_cran()
state <- create_test_workflow_state()
state$current_step <- 1
expect_silent({
    validation <- validate_current_step(state, list(project_name = NULL))
  })
expect_false(validation$is_valid)
expect_silent({
    validation <- validate_current_step(state, list(project_name = NA))
  })
