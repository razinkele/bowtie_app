# Extracted from test-guided-workflow-performance.R:145

# prequel ----------------------------------------------------------------------
library(testthat)
library(shiny)
library(microbenchmark)

# test -------------------------------------------------------------------------
skip_on_cran()
state <- create_test_workflow_state()
state$current_step <- 1
long_text <- paste(rep("Lorem ipsum dolor sit amet, ", 200), collapse = "")
input <- list(
    project_name = long_text,
    project_description = long_text
  )
expect_silent({
    validation <- validate_current_step(state, input)
    updated_state <- save_step_data(state, input)
  })
expect_true(validation$is_valid)
