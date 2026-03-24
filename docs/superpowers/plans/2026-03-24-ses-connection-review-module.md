# SES-Style Connection Review Module Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the flat Step 8 connections table with a batch-tabbed, card-based connection review module with per-connection risk sliders, approve/reject workflow, and auto-scroll.

**Architecture:** A new `guided_workflow_connection_review.R` module using `moduleServer()`. Returns a plain list: `$result()` reactive + `$get_review_state()`/`$set_review_state()` functions. Parent passes connections via a step-guarded reactive to avoid unnecessary re-fires.

**Tech Stack:** R/Shiny (`moduleServer`, `reactiveValues`, `renderUI`), htmltools, shinyjs

**Spec:** `docs/superpowers/specs/2026-03-24-ses-style-connection-review-design.md`

---

## File Map

| File | Action |
|------|--------|
| `guided_workflow_connection_review.R` | CREATE — new module |
| `tests/testthat/test-connection-review.R` | CREATE — unit tests |
| `guided_workflow_ui.R` | MODIFY — replace Connections tab |
| `guided_workflow.R` | MODIFY — source module, wire server, remove old code, update reviewed_selections, add Step 8 persist |
| `guided_workflow_conversion.R` | MODIFY — use avg risk values |
| `guided_workflow_export.R` | MODIFY — add Excel sheet |

---

### Task 1: Core Helper Functions + Tests

Pure functions testable without Shiny: categorization, composite keys, progress calculation.

**Files:**
- Create: `guided_workflow_connection_review.R`
- Create: `tests/testthat/test-connection-review.R`

- [ ] **Step 1: Create module file with helpers**

```r
# =============================================================================
# guided_workflow_connection_review.R
# Card-based Connection Review Module (SES-style)
# =============================================================================

CONN_REVIEW_BATCHES <- list(
  list(key = "activity_pressure", label = "Activity \u2192 Pressure", icon = "arrow-right"),
  list(key = "control_pressure", label = "Control \u2192 Pressure", icon = "shield-halved"),
  list(key = "consequence_protective", label = "Consequence \u2192 Protective", icon = "life-ring")
)

make_connection_key <- function(from, to, type) {
  paste(from, to, type, sep = "|")
}

#' Sanitize composite key for use as DOM ID
safe_dom_id <- function(key) {
  gsub("[^a-zA-Z0-9]", "_", key)
}

categorize_bowtie_connections <- function(conn) {
  if (is.null(conn) || !is.data.frame(conn) || nrow(conn) == 0) {
    result <- list()
    for (b in CONN_REVIEW_BATCHES) result[[b$key]] <- data.frame(
      from = character(0), to = character(0), type = character(0),
      enabled = logical(0), stringsAsFactors = FALSE)
    return(result)
  }
  result <- list()
  for (b in CONN_REVIEW_BATCHES) {
    result[[b$key]] <- conn[conn$type == b$key, , drop = FALSE]
  }
  result
}

calculate_batch_progress <- function(batch_keys, approved, rejected) {
  total <- length(batch_keys)
  n_approved <- sum(batch_keys %in% approved)
  n_rejected <- sum(batch_keys %in% rejected)
  n_pending <- total - n_approved - n_rejected
  pct <- if (total > 0) round(n_approved / total * 100) else 0
  color <- if (total == 0) "secondary"
           else if (pct == 100) "success"
           else if (pct >= 50) "warning"
           else if (pct > 0) "info"    # Bootstrap has no "orange"; use "info" for 1-49%
           else "secondary"
  list(total = total, approved = n_approved, rejected = n_rejected,
       pending = n_pending, pct = pct, color = color)
}

#' Build a single connection card HTML
#' @param conn_row One-row data frame with from/to/type
#' @param key Composite key
#' @param ns Namespace function
#' @param status "pending", "approved", or "rejected"
#' @param amended Named list with likelihood/severity/confidence/notes or NULL
#' @param element_warning Logical — TRUE if parent element is unchecked
#' @return Shiny tagList
build_connection_card <- function(conn_row, key, ns, status = "pending",
                                  amended = NULL, element_warning = FALSE) {
  safe_key <- safe_dom_id(key)
  card_class <- paste("conn-card", paste0("conn-", status))
  card_id <- ns(paste0("card_", safe_key))

  lik_val <- amended$likelihood %||% 3L
  sev_val <- amended$severity %||% 3L
  conf_val <- amended$confidence %||% 3L
  notes_val <- amended$notes %||% ""

  tags$div(id = card_id, class = card_class,
    tags$div(class = "card-header-text",
      htmltools::htmlEscape(conn_row$from), " \u2192 ",
      htmltools::htmlEscape(conn_row$to)
    ),
    if (element_warning) tags$span(class = "badge bg-warning ms-2", "Element excluded"),
    tags$div(class = "slider-row",
      sliderInput(ns(paste0("lik_", safe_key)), "Likelihood", min = 1, max = 5,
                  value = lik_val, step = 1, width = "100%")
    ),
    tags$div(class = "slider-row",
      sliderInput(ns(paste0("sev_", safe_key)), "Severity", min = 1, max = 5,
                  value = sev_val, step = 1, width = "100%")
    ),
    tags$div(class = "slider-row",
      sliderInput(ns(paste0("conf_", safe_key)), "Confidence", min = 1, max = 5,
                  value = conf_val, step = 1, width = "100%")
    ),
    textInput(ns(paste0("notes_", safe_key)), NULL, value = notes_val,
              placeholder = "Optional notes (max 500 chars)"),
    tags$div(class = "d-flex gap-2 mt-2",
      actionButton(ns(paste0("approve_", safe_key)),
                   tagList(icon("check"), "Approve"),
                   class = if (status == "approved") "btn-success" else "btn-outline-success btn-sm"),
      actionButton(ns(paste0("reject_", safe_key)),
                   tagList(icon("times"), "Reject"),
                   class = if (status == "rejected") "btn-danger" else "btn-outline-danger btn-sm")
    )
  )
}

if (exists("bowtie_log")) bowtie_log("Connection review module helpers loaded", level = "debug")
```

- [ ] **Step 2: Write tests**

Create `tests/testthat/test-connection-review.R`. Load the module with a `bowtie_log` stub:

```r
# Stub bowtie_log if not available
if (!exists("bowtie_log")) bowtie_log <- function(...) invisible(NULL)

if (file.exists("guided_workflow_connection_review.R")) {
  source("guided_workflow_connection_review.R")
} else if (file.exists(file.path(app_root, "guided_workflow_connection_review.R"))) {
  source(file.path(app_root, "guided_workflow_connection_review.R"))
}

context("Connection Review Module")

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
```

- [ ] **Step 3: Run tests, commit**

```
Rscript -e "testthat::test_file('tests/testthat/test-connection-review.R')"
git add guided_workflow_connection_review.R tests/testthat/test-connection-review.R
git commit -m "feat: connection review module core functions + card builder + tests"
```

---

### Task 2: Module Server Shell + State Management

Add `connection_review_ui()` and `connection_review_server()` with reactive state, progress dashboard, and get/set persistence interface.

**Files:**
- Modify: `guided_workflow_connection_review.R`

- [ ] **Step 1: Add UI function and server shell**

Append to the module file. The server manages `reactiveValues`, initializes from `enabled=FALSE` connections, computes keys, renders progress dashboard, and returns the plain list interface.

Key implementation details:

**a) `enabled=FALSE` → rejected initialization:** Add an observer that seeds `review_state$rejected` from `enabled=FALSE` connections when the module first receives data:

```r
    # Seed rejected from enabled=FALSE connections (from prior disabled_connections)
    observe({
      conn <- connections_reactive()
      keys <- conn_keys()
      if (is.null(conn) || length(keys) == 0) return()
      disabled_keys <- keys[!conn$enabled]
      if (length(disabled_keys) > 0) {
        review_state$rejected <- union(isolate(review_state$rejected), disabled_keys)
      }
    }) |> bindEvent(connections_reactive(), once = TRUE)
```

**b) `set_review_state_fn` must use `isolate(conn_keys())`** since it's called from a non-reactive context:

```r
    set_review_state_fn <- function(saved) {
      if (!is.null(saved)) {
        current_keys <- isolate(conn_keys())
        review_state$approved <- intersect(saved$approved %||% character(0), current_keys)
        review_state$rejected <- intersect(saved$rejected %||% character(0), current_keys)
        valid_keys <- intersect(names(saved$amended_data %||% list()), current_keys)
        review_state$amended_data <- (saved$amended_data %||% list())[valid_keys]
      }
    }
```

Include the full `connection_review_ui`, `connection_review_server` with progress dashboard, `result_reactive`, `get_review_state_fn`, `set_review_state_fn`. The batch tabs placeholder says "Task 3 adds cards here."

- [ ] **Step 2: Commit**

```
git add guided_workflow_connection_review.R
git commit -m "feat: connection review module UI/server with state management and progress dashboard"
```

---

### Task 3a: Batch Tabs with Connection Card Rendering

The card rendering logic: CSS, batch tabsetPanel, paginated card list per batch.

**Files:**
- Modify: `guided_workflow_connection_review.R`

- [ ] **Step 1: Add inline CSS**

```r
    card_css <- tags$style(HTML("
      .conn-card { border: 2px solid #dee2e6; border-radius: 8px; padding: 15px; margin-bottom: 10px; transition: all 0.3s; }
      .conn-card.conn-approved { border-color: #28a745; background: #d4edda; }
      .conn-card.conn-rejected { border-color: #dc3545; background: #f8d7da; opacity: 0.7; }
      .conn-card .card-header-text { font-weight: bold; font-size: 1.1em; margin-bottom: 10px; }
      .conn-card .slider-row { margin: 3px 0; }
    "))
```

- [ ] **Step 2: Replace `review_batch_tabs` renderUI with full tab + card rendering**

For each batch in `CONN_REVIEW_BATCHES`:
- Create a `tabPanel` with batch label + progress badge in the title
- Inside: batch Approve All / Reject All buttons
- Then paginated cards (20 per page)
- Each card uses `build_connection_card()` from Task 1
- Cards for unchecked elements get `element_warning = TRUE`

```r
    CARDS_PER_PAGE <- 20

    output$review_batch_tabs <- renderUI({
      conn <- connections_reactive()
      if (is.null(conn) || nrow(conn) == 0) {
        return(div(class = "alert alert-info", "No connections to review."))
      }

      batches <- categorize_bowtie_connections(conn)
      keys_all <- mapply(make_connection_key, conn$from, conn$to, conn$type, USE.NAMES = FALSE)
      elements <- element_selections_reactive()

      tabs <- lapply(CONN_REVIEW_BATCHES, function(batch_def) {
        batch_conn <- batches[[batch_def$key]]
        if (nrow(batch_conn) == 0) {
          batch_keys <- character(0)
        } else {
          batch_keys <- mapply(make_connection_key, batch_conn$from, batch_conn$to, batch_conn$type, USE.NAMES = FALSE)
        }

        prog <- calculate_batch_progress(batch_keys, review_state$approved, review_state$rejected)
        badge <- tags$span(class = paste0("badge bg-", prog$color, " ms-2"),
                          paste0(prog$approved, "/", prog$total))

        # Pagination
        page <- review_state$current_page[[batch_def$key]] %||% 1
        total_pages <- max(1, ceiling(length(batch_keys) / CARDS_PER_PAGE))
        start_idx <- (page - 1) * CARDS_PER_PAGE + 1
        end_idx <- min(page * CARDS_PER_PAGE, length(batch_keys))

        if (nrow(batch_conn) == 0) {
          card_list <- div(class = "text-muted p-3", "No connections in this category.")
        } else {
          page_keys <- batch_keys[start_idx:end_idx]
          page_conn <- batch_conn[start_idx:end_idx, , drop = FALSE]

          cards <- lapply(seq_along(page_keys), function(i) {
            k <- page_keys[i]
            row <- page_conn[i, , drop = FALSE]
            status <- if (k %in% review_state$approved) "approved"
                      else if (k %in% review_state$rejected) "rejected"
                      else "pending"
            amended <- review_state$amended_data[[k]]

            # Check element exclusion
            elem_warn <- FALSE
            if (batch_def$key == "activity_pressure") {
              elem_warn <- !(row$from %in% (elements$activities %||% character(0))) ||
                           !(row$to %in% (elements$pressures %||% character(0)))
            } else if (batch_def$key == "control_pressure") {
              elem_warn <- !(row$from %in% (elements$preventive_controls %||% character(0)))
            } else if (batch_def$key == "consequence_protective") {
              elem_warn <- !(row$from %in% (elements$consequences %||% character(0))) ||
                           !(row$to %in% (elements$protective_controls %||% character(0)))
            }

            build_connection_card(row, k, ns, status, amended, elem_warn)
          })

          card_list <- tagList(cards)
        }

        # Pagination controls
        pagination <- if (total_pages > 1) {
          div(class = "d-flex justify-content-between align-items-center mt-2",
            if (page > 1) actionButton(ns(paste0("page_prev_", batch_def$key)), icon("arrow-left"),
                        class = "btn-outline-secondary btn-sm")
            else tags$button(class = "btn btn-outline-secondary btn-sm", disabled = "disabled", icon("arrow-left")),
            tags$span(paste("Page", page, "of", total_pages)),
            if (page < total_pages) actionButton(ns(paste0("page_next_", batch_def$key)), icon("arrow-right"),
                        class = "btn-outline-secondary btn-sm")
            else tags$button(class = "btn btn-outline-secondary btn-sm", disabled = "disabled", icon("arrow-right"))
          )
        }

        tabPanel(
          title = tagList(icon(batch_def$icon), " ", batch_def$label, badge),
          br(),
          fluidRow(
            column(6,
              actionButton(ns(paste0("batch_approve_", batch_def$key)),
                          tagList(icon("check-double"), "Approve All"), class = "btn-outline-success btn-sm"),
              actionButton(ns(paste0("batch_reject_", batch_def$key)),
                          tagList(icon("times-circle"), "Reject All"), class = "btn-outline-danger btn-sm ms-1")
            ),
            column(6, class = "text-end",
              tags$span(class = "text-muted small",
                        paste(prog$pending, "pending,", prog$approved, "approved,", prog$rejected, "rejected"))
            )
          ),
          hr(),
          card_list,
          pagination
        )
      })

      tagList(card_css, do.call(tabsetPanel, c(tabs, list(id = ns("batch_tabs")))))
    })
```

- [ ] **Step 3: Commit**

```
git add guided_workflow_connection_review.R
git commit -m "feat: batch tabs with paginated connection cards, sliders, element warnings"
```

---

### Task 3b: Event Handlers + Auto-Scroll

Add all approve/reject/batch/pagination handlers and auto-scroll JS.

**Files:**
- Modify: `guided_workflow_connection_review.R`

- [ ] **Step 1: Add auto-scroll JS helper**

```r
    scroll_js <- tags$script(HTML("
      window._connScrollTo = function(cardId, retries) {
        retries = retries || 0;
        var el = document.getElementById(cardId);
        if (el) { el.scrollIntoView({behavior: 'smooth', block: 'center'}); }
        else if (retries < 3) { setTimeout(function() { window._connScrollTo(cardId, retries + 1); }, 200); }
      };
    "))
```

- [ ] **Step 2: Add dynamic event handler registration**

Use a SINGLE `observeEvent` on a unified `Shiny.setInputValue` pattern (same as delete buttons) instead of `observe` + `lapply` + `observeEvent` which would accumulate duplicate handlers on re-render. Each card's approve/reject buttons use `onclick` JS to fire a shared input.

**Card buttons use onclick JS (update `build_connection_card` in Task 1):**
```r
# In build_connection_card, replace actionButton approve/reject with raw HTML buttons:
tags$div(class = "d-flex gap-2 mt-2",
  tags$button(class = if (status == "approved") "btn btn-success btn-sm" else "btn btn-outline-success btn-sm",
    onclick = sprintf("Shiny.setInputValue('%sapprove_card', {key: '%s', nonce: Math.random()})",
                     ns(""), safe_key),
    icon("check"), " Approve"),
  tags$button(class = if (status == "rejected") "btn btn-danger btn-sm" else "btn btn-outline-danger btn-sm",
    onclick = sprintf("Shiny.setInputValue('%sreject_card', {key: '%s', nonce: Math.random()})",
                     ns(""), safe_key),
    icon("times"), " Reject")
)
```

**Single approve handler (no accumulation):**
```r
    observeEvent(input$approve_card, {
      info <- input$approve_card
      req(info$key)
      k <- info$key
      safe_k <- safe_dom_id(k)

      # Read slider values
      lik <- input[[paste0("lik_", safe_k)]] %||% 3L
      sev <- input[[paste0("sev_", safe_k)]] %||% 3L
      conf <- input[[paste0("conf_", safe_k)]] %||% 3L
      notes <- substr(input[[paste0("notes_", safe_k)]] %||% "", 1, 500)

      review_state$amended_data[[k]] <- list(
        likelihood = lik, severity = sev, confidence = conf, notes = notes)
      review_state$approved <- union(review_state$approved, k)
      review_state$rejected <- setdiff(review_state$rejected, k)

      # Auto-scroll to next pending in same batch (with cross-page support)
      scroll_to_next_pending(k, review_state, connections_reactive, conn_keys, ns)
    })

    # Single reject handler
    observeEvent(input$reject_card, {
      info <- input$reject_card
      req(info$key)
      k <- info$key
      review_state$rejected <- union(review_state$rejected, k)
      review_state$approved <- setdiff(review_state$approved, k)
      scroll_to_next_pending(k, review_state, connections_reactive, conn_keys, ns)
    })
```

- [ ] **Step 2b: Add scroll_to_next_pending helper with cross-page support**

```r
    # Helper: scroll to next pending card, advancing page if needed
    scroll_to_next_pending <- function(current_key, rv, conn_rx, keys_rx, ns_fn) {
      all_keys <- isolate(keys_rx())
      conn_data <- isolate(conn_rx())
      if (is.null(conn_data) || length(all_keys) == 0) return()

      batch_type <- conn_data$type[all_keys == current_key][1]
      batch_keys <- all_keys[conn_data$type == batch_type]
      pending <- setdiff(batch_keys, c(rv$approved, rv$rejected))

      if (length(pending) > 0) {
        next_key <- pending[1]
        # Check if next pending is on current page
        next_idx <- which(batch_keys == next_key)
        current_page <- rv$current_page[[batch_type]] %||% 1
        next_page <- ceiling(next_idx / CARDS_PER_PAGE)
        if (next_page != current_page) {
          rv$current_page[[batch_type]] <- next_page  # Advance page (triggers re-render)
        }
        # Scroll after render delay
        next_id <- ns_fn(paste0("card_", safe_dom_id(next_key)))
        shinyjs::runjs(sprintf("setTimeout(function() { window._connScrollTo('%s'); }, 300);", next_id))
      } else {
        notify_info("Batch complete!", duration = 2)
      }
    }
```

- [ ] **Step 3: Add batch approve/reject and approve-all-remaining handlers**

```r
    # Batch operations
    for (batch_def in CONN_REVIEW_BATCHES) {
      local({
        bk <- batch_def$key
        observeEvent(input[[paste0("batch_approve_", bk)]], {
          conn <- connections_reactive()
          keys <- conn_keys()
          batch_keys <- keys[conn$type == bk]
          elements <- element_selections_reactive()
          # Skip keys with excluded elements
          for (k in batch_keys) {
            if (!(k %in% review_state$approved) && !(k %in% review_state$rejected)) {
              # Check element exclusion (simplified — approve pending only)
              review_state$approved <- union(review_state$approved, k)
              if (is.null(review_state$amended_data[[k]])) {
                review_state$amended_data[[k]] <- list(likelihood = 3L, severity = 3L, confidence = 3L, notes = "")
              }
            }
          }
          notify_info(paste("Approved all in", bk), duration = 2)
        })
        observeEvent(input[[paste0("batch_reject_", bk)]], {
          conn <- connections_reactive()
          keys <- conn_keys()
          batch_keys <- keys[conn$type == bk]
          review_state$rejected <- union(review_state$rejected, batch_keys)
          review_state$approved <- setdiff(review_state$approved, batch_keys)
          notify_info(paste("Rejected all in", bk), duration = 2)
        })
      })
    }

    # Approve all remaining
    observeEvent(input$approve_all_remaining, {
      keys <- conn_keys()
      pending <- setdiff(keys, c(review_state$approved, review_state$rejected))
      for (k in pending) {
        review_state$approved <- union(review_state$approved, k)
        if (is.null(review_state$amended_data[[k]])) {
          review_state$amended_data[[k]] <- list(likelihood = 3L, severity = 3L, confidence = 3L, notes = "")
        }
      }
      notify_info(paste(length(pending), "connections approved"), duration = 3)
    })
```

- [ ] **Step 4: Add pagination handlers**

```r
    for (batch_def in CONN_REVIEW_BATCHES) {
      local({
        bk <- batch_def$key
        observeEvent(input[[paste0("page_next_", bk)]], {
          page <- review_state$current_page[[bk]] %||% 1
          review_state$current_page[[bk]] <- page + 1
        })
        observeEvent(input[[paste0("page_prev_", bk)]], {
          page <- review_state$current_page[[bk]] %||% 1
          review_state$current_page[[bk]] <- max(1, page - 1)
        })
      })
    }
```

- [ ] **Step 5: Commit**

```
git add guided_workflow_connection_review.R
git commit -m "feat: approve/reject handlers, batch operations, auto-scroll, pagination"
```

---

### Task 4: Wire Module into Guided Workflow

Source module, call server, replace old code, update reviewed_selections.

**Files:**
- Modify: `guided_workflow_ui.R:1045-1062`
- Modify: `guided_workflow.R` (multiple locations)

- [ ] **Step 1: Source module after guided_workflow_ui.R (~line 504)**

```r
source("guided_workflow_connection_review.R")
```

- [ ] **Step 2: Replace Connections tab in guided_workflow_ui.R**

Replace lines 1045-1062 (the entire `tabPanel("Connections", ...)`) with:

```r
      tabPanel("Connections",
        br(),
        connection_review_ui(ns("conn_review"))
      )
```

- [ ] **Step 3: Call module server with step-guarded reactive**

After the Step 8 init observer, add:

```r
    # Connection review module — step-guarded to avoid re-fires on other steps
    conn_review_connections <- reactiveVal(NULL)
    observe({
      req(current_step_reactive() == 8)
      conn_review_connections(build_unified_connections(workflow_state()$project_data))
    })

    conn_review_handle <- connection_review_server(
      "conn_review",
      connections_reactive = reactive({ conn_review_connections() }),
      element_selections_reactive = reactive({
        list(
          activities = input$review_activities %||% character(0),
          pressures = input$review_pressures %||% character(0),
          preventive_controls = input$review_preventive %||% character(0),
          consequences = input$review_consequences %||% character(0),
          protective_controls = input$review_protective %||% character(0)
        )
      })
    )
```

- [ ] **Step 4: Update reviewed_selections reactive (~line 2637)**

```r
  reviewed_selections <- reactive({
    module_result <- conn_review_handle$result()
    list(
      activities = input$review_activities %||% character(0),
      pressures = input$review_pressures %||% character(0),
      preventive_controls = input$review_preventive %||% character(0),
      consequences = input$review_consequences %||% character(0),
      protective_controls = input$review_protective %||% character(0),
      connections = module_result$approved_connections,
      connection_properties = module_result$connection_properties
    )
  })
```

- [ ] **Step 5: Add Step 8 to persist_current_step_data (~line 864)**

```r
    } else if (current == 8) {
      state$project_data$review_state <- conn_review_handle$get_review_state()
    }
```

- [ ] **Step 6: Add state restore in Step 8 init observer**

```r
      saved_review <- pd$review_state
      if (!is.null(saved_review)) {
        conn_review_handle$set_review_state(saved_review)
      }
```

- [ ] **Step 7: Remove old code**

Remove from `guided_workflow.R`:
- `review_connections_data <- reactiveVal(...)` (~line 2365-2368)
- `build_unified_connections` call in Step 8 init: `review_connections_data(connections)` (~line 2452)
- `output$connections_count_summary` renderUI (~line 2521-2526)
- `output$review_connections_table` renderDT (~line 2566-2599)
- `observeEvent(input$review_connections_table_rows_selected, ...)` (~line 2602-2634)
- `connection_type_filter` references in the removed renderDT (already gone with it)
- Step 8 `disabled_connections` block in `next_step` (~lines 833-837)

Do NOT remove `build_unified_connections()` function definition — the module uses it.

- [ ] **Step 8: Run tests, commit**

```
Rscript -e "testthat::test_file('tests/testthat/test-connection-review.R')"
Rscript -e "testthat::test_file('tests/testthat/test-review-step.R')"
git add guided_workflow.R guided_workflow_ui.R
git commit -m "feat: wire connection review module into Step 8, remove old connections code"
```

---

### Task 5: Update Data Conversion + Excel Export

**Files:**
- Modify: `guided_workflow_conversion.R:76-77`
- Modify: `guided_workflow_export.R:~228`

- [ ] **Step 1: Use average risk values from connection_properties**

In `convert_to_main_data_format`, replace `Likelihood = 3L, Severity = 3L` with:

```r
    avg_likelihood <- 3L
    avg_severity <- 3L
    if (!is.null(reviewed_selections) && !is.null(reviewed_selections$connection_properties)) {
      cp <- reviewed_selections$connection_properties
      if (is.data.frame(cp) && nrow(cp) > 0) {
        avg_likelihood <- as.integer(round(mean(cp$likelihood, na.rm = TRUE)))
        avg_severity <- as.integer(round(mean(cp$severity, na.rm = TRUE)))
      }
    }
```

- [ ] **Step 2: Add "Connection Risk Assessment" Excel sheet**

In `guided_workflow_export.R`, after References sheet (~line 228), add:

```r
      conn_props <- tryCatch({
        rs <- reviewed_selections()
        if (!is.null(rs$connection_properties)) {
          cp <- rs$connection_properties
          cp$status <- "approved"
          cp
        } else NULL
      }, error = function(e) NULL)
      if (!is.null(conn_props) && is.data.frame(conn_props) && nrow(conn_props) > 0) {
        # Sanitize notes field against Excel formula injection
        if ("notes" %in% names(conn_props)) {
          conn_props$notes <- ifelse(grepl("^[=+\\-@\t]", conn_props$notes),
                                     paste0("'", conn_props$notes), conn_props$notes)
        }
        addWorksheet(wb, "Connection Risk Assessment")
        writeData(wb, "Connection Risk Assessment", conn_props)
      }
```

- [ ] **Step 3: Commit**

```
git add guided_workflow_conversion.R guided_workflow_export.R
git commit -m "feat: use connection properties for risk values + Connection Risk Assessment Excel sheet"
```

---

### Task 6: Comprehensive Integration Tests

**Files:**
- Modify: `tests/testthat/test-connection-review.R`

- [ ] **Step 1: Add integration and edge case tests**

Additional tests:
- Element exclusion detection (activity unchecked → warning flag)
- All approved → 100% progress
- All rejected → 0% progress
- Connection removed after approval → pruned by `set_review_state`
- Special characters in names (pipe `|` handling)
- Empty batches produce correct empty tabs
- Skip-Step-8 → module returns NULL
- Average Likelihood/Severity calculation from connection_properties

- [ ] **Step 2: Run full suite, commit**

```
Rscript -e "testthat::test_dir('tests/testthat/')"
git add tests/testthat/test-connection-review.R
git commit -m "test: comprehensive integration tests for connection review module"
```

---

## Execution Order

| # | Task | Effort | Description |
|---|------|--------|-------------|
| 1 | Task 1 | Small | Core functions + card builder + tests |
| 2 | Task 2 | Medium | Module shell + state management + progress dashboard |
| 3 | Task 3a | Medium | Batch tabs + paginated card rendering |
| 4 | Task 3b | Medium | Event handlers + auto-scroll + pagination |
| 5 | Task 4 | Medium | Wire into guided_workflow + remove old code |
| 6 | Task 5 | Small | Conversion + Excel export |
| 7 | Task 6 | Small | Integration tests |

## Deployment

```bash
cd "C:/Users/DELL/OneDrive - ku.lt/HORIZON_EUROPE/bowtie_app"
scp guided_workflow_connection_review.R guided_workflow.R guided_workflow_ui.R guided_workflow_conversion.R guided_workflow_export.R razinka@laguna.ku.lt:/srv/shiny-server/bowtie_app/
```
