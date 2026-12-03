# Extracted from test-guided-workflow-performance.R:405

# prequel ----------------------------------------------------------------------
library(testthat)
library(shiny)
library(microbenchmark)

# test -------------------------------------------------------------------------
skip_on_cran()
start_time <- Sys.time()
state <- create_test_workflow_state()
for (step in 1:9) {
    state$current_step <- step

    if (step == 1) {
      input <- list(project_name = "Perf Test")
      state <- save_step_data(state, input)
    } else if (step == 2) {
      input <- list(problem_statement = "Test Problem")
      state <- save_step_data(state, input)
    } else {
      state <- save_step_data(state, list())
    }

    state$completed_steps <- c(state$completed_steps, step)
  }
elapsed <- as.numeric(difftime(Sys.time(), start_time, units = "secs"))
expect_lt(elapsed, 1, 
           info = paste("Complete workflow took:", round(elapsed, 3), "seconds"))
