# Extracted from test-guided-workflow-performance.R:27

# prequel ----------------------------------------------------------------------
library(testthat)
library(shiny)
library(microbenchmark)

# test -------------------------------------------------------------------------
skip_on_cran()
result <- microbenchmark(
    create_test_workflow_state(),
    times = 100
  )
mean_time <- mean(result$time) / 1e6
expect_lt(mean_time, 10, 
           info = paste("Mean initialization time:", round(mean_time, 2), "ms"))
