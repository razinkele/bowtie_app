# Extracted from test-guided-workflow-performance.R:254

# prequel ----------------------------------------------------------------------
library(testthat)
library(shiny)
library(microbenchmark)

# test -------------------------------------------------------------------------
skip_on_cran()
state <- create_test_workflow_state()
state$project_data$activities <- paste0("Activity_", 1:50)
state$project_data$pressures <- paste0("Pressure_", 1:50)
obj_size <- object.size(state)
size_kb <- as.numeric(obj_size) / 1024
expect_lt(size_kb, 100, 
           info = paste("State size:", round(size_kb, 2), "KB"))
