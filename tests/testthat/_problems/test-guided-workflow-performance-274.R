# Extracted from test-guided-workflow-performance.R:274

# prequel ----------------------------------------------------------------------
library(testthat)
library(shiny)
library(microbenchmark)

# test -------------------------------------------------------------------------
skip_on_cran()
initial_state <- create_test_workflow_state()
initial_size <- object.size(initial_state)
state <- initial_state
for (i in 1:1000) {
    state$current_step <- (i %% 9) + 1
  }
final_size <- object.size(state)
size_increase <- as.numeric(final_size - initial_size) / 1024
expect_lt(size_increase, 10, 
           info = paste("Size increase:", round(size_increase, 2), "KB"))
