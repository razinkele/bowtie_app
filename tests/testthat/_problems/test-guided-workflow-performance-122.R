# Extracted from test-guided-workflow-performance.R:122

# prequel ----------------------------------------------------------------------
library(testthat)
library(shiny)
library(microbenchmark)

# test -------------------------------------------------------------------------
skip_on_cran()
state <- create_test_workflow_state()
large_pressure_list <- paste0("Pressure_", 1:100)
state$project_data$pressures <- large_pressure_list
expect_equal(length(state$project_data$pressures), 100)
start_time <- Sys.time()
state$current_step <- 3
save_step_data(state, list())
elapsed <- as.numeric(difftime(Sys.time(), start_time, units = "secs"))
expect_lt(elapsed, 1, info = "Should handle 100 pressures in under 1 second")
