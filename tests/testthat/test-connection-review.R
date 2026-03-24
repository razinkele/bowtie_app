# Stub bowtie_log if not available
if (!exists("bowtie_log")) bowtie_log <- function(...) invisible(NULL)

# Ensure Shiny is loaded so tags/sliderInput/textInput/icon are available
if (!requireNamespace("shiny", quietly = TRUE)) stop("shiny package required")
library(shiny)

# Find app root
if (exists("app_root")) {
  source(file.path(app_root, "guided_workflow_connection_review.R"))
} else if (file.exists("guided_workflow_connection_review.R")) {
  source("guided_workflow_connection_review.R")
} else {
  stop("Cannot find guided_workflow_connection_review.R")
}

context("Connection Review Module — Core Functions")

test_conn <- data.frame(
  from = c("Ship", "Port", "Speed limit", "Habitat", "MPA"),
  to = c("Noise", "Chemical", "Noise", "MPA", "Habitat"),
  type = c("activity_pressure", "activity_pressure", "control_pressure",
           "consequence_protective", "consequence_protective"),
  enabled = c(TRUE, TRUE, TRUE, FALSE, TRUE), stringsAsFactors = FALSE)

test_that("make_connection_key produces stable unique keys", {
  k1 <- make_connection_key("Ship", "Noise", "activity_pressure")
  k2 <- make_connection_key("Port", "Chemical", "activity_pressure")
  expect_equal(k1, "Ship|Noise|activity_pressure")
  expect_true(k1 != k2)
})

test_that("safe_dom_id sanitizes special characters", {
  expect_equal(safe_dom_id("Ship|Noise|activity_pressure"), "Ship_Noise_activity_pressure")
  expect_equal(safe_dom_id("A B|C&D|t"), "A_B_C_D_t")
})

test_that("categorize splits by type correctly", {
  batches <- categorize_bowtie_connections(test_conn)
  expect_equal(nrow(batches$activity_pressure), 2)
  expect_equal(nrow(batches$control_pressure), 1)
  expect_equal(nrow(batches$consequence_protective), 2)
})

test_that("categorize handles NULL and empty", {
  expect_equal(length(categorize_bowtie_connections(NULL)), 3)
  expect_equal(nrow(categorize_bowtie_connections(NULL)$activity_pressure), 0)
  expect_equal(length(categorize_bowtie_connections(data.frame())), 3)
})

test_that("progress calculation is correct", {
  keys <- c("a|b|t", "c|d|t", "e|f|t")
  p <- calculate_batch_progress(keys, approved = c("a|b|t"), rejected = c("c|d|t"))
  expect_equal(p$total, 3)
  expect_equal(p$approved, 1)
  expect_equal(p$rejected, 1)
  expect_equal(p$pending, 1)
  expect_equal(p$pct, 33)
})

test_that("progress colors are valid Bootstrap classes", {
  p100 <- calculate_batch_progress(c("a"), c("a"), character(0))
  expect_equal(p100$color, "success")
  p0 <- calculate_batch_progress(c("a"), character(0), character(0))
  expect_equal(p0$color, "secondary")
  pempty <- calculate_batch_progress(character(0), character(0), character(0))
  expect_equal(pempty$color, "secondary")
  p50 <- calculate_batch_progress(c("a", "b"), c("a"), character(0))
  expect_equal(p50$color, "warning")
  p25 <- calculate_batch_progress(c("a", "b", "c", "d"), c("a"), character(0))
  expect_equal(p25$color, "info")
})

test_that("build_connection_card produces valid HTML with escaped names", {
  row <- data.frame(from = "<script>alert(1)</script>", to = "Normal", type = "activity_pressure",
                    stringsAsFactors = FALSE)
  key <- make_connection_key(row$from, row$to, row$type)
  card <- build_connection_card(row, key, identity, "pending")
  html <- as.character(card)
  expect_false(grepl("<script>", html, fixed = TRUE))
  expect_true(grepl("&lt;script&gt;", html, fixed = TRUE))
})

test_that("build_connection_card has approve/reject buttons with setInputValue", {
  row <- data.frame(from = "Ship", to = "Noise", type = "activity_pressure", stringsAsFactors = FALSE)
  key <- make_connection_key(row$from, row$to, row$type)
  card <- build_connection_card(row, key, function(x) paste0("test-", x), "pending")
  html <- as.character(card)
  expect_true(grepl("Shiny.setInputValue", html))
  expect_true(grepl("test-approve_card", html))
  expect_true(grepl("test-reject_card", html))
})

test_that("build_connection_card uses amended values when provided", {
  row <- data.frame(from = "Ship", to = "Noise", type = "activity_pressure", stringsAsFactors = FALSE)
  key <- make_connection_key(row$from, row$to, row$type)
  amended <- list(likelihood = 5, severity = 1, confidence = 4, notes = "Test note")
  card <- build_connection_card(row, key, identity, "approved", amended)
  html <- as.character(card)
  expect_true(grepl("conn-approved", html))
  expect_true(grepl("btn-success", html))
})

test_that("state round-trip survives JSON", {
  state <- list(
    approved = c("Ship|Noise|activity_pressure"),
    rejected = c("Port|Chemical|activity_pressure"),
    amended_data = list("Ship|Noise|activity_pressure" = list(likelihood = 4, severity = 5, confidence = 3, notes = "High"))
  )
  json <- jsonlite::toJSON(state, auto_unbox = TRUE)
  restored <- jsonlite::fromJSON(json, simplifyVector = FALSE)
  expect_equal(as.character(unlist(restored$approved)), state$approved)
  expect_equal(restored$amended_data[["Ship|Noise|activity_pressure"]]$likelihood, 4)
})

test_that("CARDS_PER_PAGE constant is defined", {
  expect_equal(CARDS_PER_PAGE, 20)
})

test_that("CONN_REVIEW_BATCHES has 3 entries", {
  expect_equal(length(CONN_REVIEW_BATCHES), 3)
  expect_equal(CONN_REVIEW_BATCHES[[1]]$key, "activity_pressure")
  expect_equal(CONN_REVIEW_BATCHES[[2]]$key, "control_pressure")
  expect_equal(CONN_REVIEW_BATCHES[[3]]$key, "consequence_protective")
})
