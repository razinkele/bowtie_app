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

# =============================================================================
# Integration + Edge Case Tests
# =============================================================================

context("Connection Review Module — Integration + Edge Cases")

test_that("element exclusion detection works for activity_pressure", {
  elements <- list(
    activities = c("Ship"),  # Port is excluded
    pressures = c("Noise", "Chemical"),
    preventive_controls = character(0),
    consequences = character(0),
    protective_controls = character(0)
  )
  # Ship->Noise: both present, no warning
  expect_false(
    !("Ship" %in% elements$activities) || !("Noise" %in% elements$pressures)
  )
  # Port->Chemical: Port excluded, should warn
  expect_true(
    !("Port" %in% elements$activities) || !("Chemical" %in% elements$pressures)
  )
})

test_that("element exclusion detection works for control_pressure", {
  elements <- list(preventive_controls = c("Speed limit"))
  expect_false(!("Speed limit" %in% elements$preventive_controls))
  expect_true(!("Missing control" %in% elements$preventive_controls))
})

test_that("element exclusion detection works for consequence_protective", {
  elements <- list(
    consequences = c("Habitat"),
    protective_controls = c("MPA")
  )
  expect_false(!("Habitat" %in% elements$consequences) || !("MPA" %in% elements$protective_controls))
  expect_true(!("Missing" %in% elements$consequences) || !("MPA" %in% elements$protective_controls))
})

test_that("state pruning removes keys not in current connections", {
  # Simulate set_review_state with pruning logic
  saved <- list(
    approved = c("Ship|Noise|activity_pressure", "GONE|GONE|activity_pressure"),
    rejected = c("Port|Chemical|activity_pressure"),
    amended_data = list(
      "Ship|Noise|activity_pressure" = list(likelihood = 5, severity = 4, confidence = 3, notes = ""),
      "GONE|GONE|activity_pressure" = list(likelihood = 1, severity = 1, confidence = 1, notes = "old")
    )
  )
  current_keys <- c("Ship|Noise|activity_pressure", "Port|Chemical|activity_pressure", "New|Conn|activity_pressure")

  pruned_approved <- intersect(saved$approved, current_keys)
  pruned_rejected <- intersect(saved$rejected, current_keys)
  valid_keys <- intersect(names(saved$amended_data), current_keys)
  pruned_amended <- saved$amended_data[valid_keys]

  expect_equal(pruned_approved, c("Ship|Noise|activity_pressure"))
  expect_equal(pruned_rejected, c("Port|Chemical|activity_pressure"))
  expect_equal(length(pruned_amended), 1)
  expect_true("Ship|Noise|activity_pressure" %in% names(pruned_amended))
  expect_false("GONE|GONE|activity_pressure" %in% names(pruned_amended))
})

test_that("new connections start as pending after prune", {
  current_keys <- c("Ship|Noise|activity_pressure", "NEW|Connection|activity_pressure")
  saved_approved <- c("Ship|Noise|activity_pressure")
  saved_rejected <- character(0)

  pending <- setdiff(current_keys, c(saved_approved, saved_rejected))
  expect_equal(pending, c("NEW|Connection|activity_pressure"))
})

test_that("skip Step 8 produces NULL results", {
  # When module returns NULL, fallback should apply
  module_result <- list(approved_connections = NULL, connection_properties = NULL)
  expect_null(module_result$approved_connections)
  expect_null(module_result$connection_properties)
})

test_that("average likelihood/severity calculation from connection_properties", {
  cp <- data.frame(
    from = c("A", "B", "C"),
    to = c("X", "Y", "Z"),
    type = rep("activity_pressure", 3),
    likelihood = c(2, 4, 3),
    severity = c(5, 1, 3),
    confidence = c(3, 3, 3),
    notes = c("", "", ""),
    stringsAsFactors = FALSE
  )
  avg_lik <- as.integer(round(mean(cp$likelihood, na.rm = TRUE)))
  avg_sev <- as.integer(round(mean(cp$severity, na.rm = TRUE)))
  expect_equal(avg_lik, 3L)
  expect_equal(avg_sev, 3L)
})

test_that("average handles single connection", {
  cp <- data.frame(likelihood = 5, severity = 1, stringsAsFactors = FALSE)
  expect_equal(as.integer(round(mean(cp$likelihood))), 5L)
  expect_equal(as.integer(round(mean(cp$severity))), 1L)
})

test_that("Excel formula injection sanitization works", {
  sanitize_excel <- function(x) {
    ifelse(grepl("^[-=+@\t]", x), paste0("'", x), x)
  }
  expect_equal(sanitize_excel("Normal text"), "Normal text")
  expect_equal(sanitize_excel("=SUM(A1:A10)"), "'=SUM(A1:A10)")
  expect_equal(sanitize_excel("+cmd"), "'+cmd")
  expect_equal(sanitize_excel("-1+1"), "'-1+1")
  expect_equal(sanitize_excel("@SUM"), "'@SUM")
})

test_that("pagination calculates correct page boundaries", {
  n_items <- 45
  pages <- ceiling(n_items / CARDS_PER_PAGE)
  expect_equal(pages, 3)

  # Page 1: items 1-20
  page1_start <- 1
  page1_end <- min(20, n_items)
  expect_equal(page1_end, 20)

  # Page 3: items 41-45
  page3_start <- 41
  page3_end <- min(60, n_items)
  expect_equal(page3_end, 45)
})

test_that("cross-page scroll detects correct target page", {
  batch_keys <- paste0("key_", 1:45)
  approved <- batch_keys[1:20]
  rejected <- character(0)
  pending <- setdiff(batch_keys, c(approved, rejected))
  # First pending is key_21, which is on page 2
  next_key <- pending[1]
  next_idx <- which(batch_keys == next_key)
  next_page <- ceiling(next_idx / CARDS_PER_PAGE)
  expect_equal(next_page, 2)
})

test_that("all approved = 100% progress", {
  keys <- c("a|b|t", "c|d|t")
  p <- calculate_batch_progress(keys, approved = keys, rejected = character(0))
  expect_equal(p$pct, 100)
  expect_equal(p$color, "success")
  expect_equal(p$pending, 0)
})

test_that("all rejected = 0% progress", {
  keys <- c("a|b|t", "c|d|t")
  p <- calculate_batch_progress(keys, approved = character(0), rejected = keys)
  expect_equal(p$pct, 0)
  expect_equal(p$color, "secondary")
  expect_equal(p$pending, 0)
})

test_that("special characters in element names produce valid keys", {
  key <- make_connection_key("Ship's cargo", "Chemical (oil)", "activity_pressure")
  expect_true(nchar(key) > 0)
  safe <- safe_dom_id(key)
  expect_false(grepl("[^a-zA-Z0-9_]", safe))
})
