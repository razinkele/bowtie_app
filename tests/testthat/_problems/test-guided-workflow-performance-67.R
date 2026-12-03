# Extracted from test-guided-workflow-performance.R:67

# prequel ----------------------------------------------------------------------
library(testthat)
library(shiny)
library(microbenchmark)

# test -------------------------------------------------------------------------
skip_on_cran()
state <- create_test_workflow_state()
state$current_step <- 1
input <- list(
    project_name = "Performance Test",
    project_location = "Test Location",
    project_type = "Marine",
    project_description = "Testing performance"
  )
result <- microbenchmark(
    save_step_data(state, input),
    times = 100
  )
mean_time <- mean(result$time) / 1e6
expect_lt(mean_time, 5, 
           info = paste("Mean save time:", round(mean_time, 2), "ms"))
