# Extracted from test-guided-workflow-performance.R:45

# prequel ----------------------------------------------------------------------
library(testthat)
library(shiny)
library(microbenchmark)

# test -------------------------------------------------------------------------
skip_on_cran()
state <- create_test_workflow_state()
state$current_step <- 1
input <- list(project_name = "Performance Test Project")
result <- microbenchmark(
    validate_current_step(state, input),
    times = 100
  )
mean_time <- mean(result$time) / 1e6
expect_lt(mean_time, 5, 
           info = paste("Mean validation time:", round(mean_time, 2), "ms"))
