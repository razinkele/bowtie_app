# Extracted from test-guided-workflow-performance.R:80

# prequel ----------------------------------------------------------------------
library(testthat)
library(shiny)
library(microbenchmark)

# test -------------------------------------------------------------------------
skip_on_cran()
result <- microbenchmark(
    create_mock_vocabulary(),
    times = 50
  )
mean_time <- mean(result$time) / 1e6
expect_lt(mean_time, 20, 
           info = paste("Mean vocabulary load time:", round(mean_time, 2), "ms"))
