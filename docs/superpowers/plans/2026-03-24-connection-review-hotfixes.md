# Connection Review Module Hotfixes

> **For agentic workers:** Execute these fixes sequentially. Each is a targeted code change.

**Goal:** Fix 1 critical + 5 high + 3 important issues found in the connection review module.

---

### Fix 1 (CRITICAL): Key mismatch — pass original key in JS onclick

**File:** `guided_workflow_connection_review.R` — `build_connection_card` function

In the onclick `sprintf` calls, replace `safe_key` with JS-escaped original `key`:

```r
# Add JS escaping helper at top of file (after safe_dom_id):
js_escape_string <- function(s) {
  s <- gsub("\\\\", "\\\\\\\\", s)
  s <- gsub("'", "\\\\'", s)
  s <- gsub("\n", "\\\\n", s, fixed = TRUE)
  s <- gsub("\r", "\\\\r", s, fixed = TRUE)
  s
}
```

In `build_connection_card`, change the button onclick to use original key:
```r
    js_key <- js_escape_string(key)
    # ... in the approve button:
    onclick = sprintf("Shiny.setInputValue('%sapprove_card', {key: '%s', nonce: Math.random()})",
                     ns(""), js_key)
    # ... same for reject button
```

### Fix 2 (HIGH): Replace `once=TRUE` with flag-based seeding

**File:** `guided_workflow_connection_review.R`

Replace the `bindEvent(once = TRUE)` observer with an idempotent guard (no flag needed — checks if key already decided):
```r
    observe({
      conn <- connections_reactive()
      keys <- conn_keys()
      if (is.null(conn) || length(keys) == 0) return()
      disabled_keys <- keys[!conn$enabled]
      already_decided <- c(isolate(review_state$approved), isolate(review_state$rejected))
      new_disabled <- setdiff(disabled_keys, already_decided)
      if (length(new_disabled) > 0) {
        review_state$rejected <- union(isolate(review_state$rejected), new_disabled)
      }
    })
```

This is safe to re-run on back-navigation — only seeds keys not already in approved/rejected.

### Fix 3 (HIGH): Batch approve skip element-excluded connections

**File:** `guided_workflow_connection_review.R` — `approve_all_batch` handler

Add element-exclusion filter before approving:
```r
    # Get element selections for filtering
    elements <- tryCatch(element_selections_reactive(), error = function(e) NULL)
    # Filter pending to exclude element-excluded connections
    if (!is.null(elements)) {
      pending <- Filter(function(k) {
        parts <- strsplit(k, "\\|")[[1]]
        # Extract type (always last segment) and reconstruct from/to from remainder
        conn_type <- parts[length(parts)]
        from_name <- parts[1]
        to_name <- if (length(parts) == 3) parts[2] else paste(parts[2:(length(parts)-1)], collapse = "|")
        # Check based on type
        if (conn_type == "activity_pressure") {
          return(from_name %in% (elements$activities %||% character(0)) &&
                 to_name %in% (elements$pressures %||% character(0)))
        } else if (conn_type == "control_pressure") {
          return(from_name %in% (elements$preventive_controls %||% character(0)))
        } else if (conn_type == "consequence_protective") {
          return(from_name %in% (elements$consequences %||% character(0)) &&
                 to_name %in% (elements$protective_controls %||% character(0)))
        }
        TRUE
      }, pending)
    }
```

Apply same to `approve_all_remaining`.

### Fix 4 (HIGH): Replace `exists("notify_info")` with `showNotification`

**File:** `guided_workflow_connection_review.R`

Replace all `if (exists("notify_info")) notify_info(...)` with:
```r
showNotification(..., type = "message", duration = 2)
```

### Fix 5 (HIGH): Add NA guard to `scroll_to_next_pending`

Add after the key lookup:
```r
      if (length(batch_type) == 0 || is.na(batch_type)) {
        return()
      }
```

### Fix 6 (HIGH): Remove broad tryCatch from `reviewed_selections`

**File:** `guided_workflow.R`

Replace the tryCatch-wrapped `reviewed_selections` with direct call:
```r
  reviewed_selections <- reactive({
    module_result <- conn_review_handle$result()
    list(
      activities = input$review_activities %||% character(0),
      ...
      connections = module_result$approved_connections,
      connection_properties = module_result$connection_properties
    )
  })
```

### Fix 7 (IMPORTANT): Add reactive key pruning

**File:** `guided_workflow_connection_review.R`

Add observer after the seeding observer:
```r
    observe({
      current <- conn_keys()
      if (length(current) == 0) return()
      isolate({
        review_state$approved <- intersect(review_state$approved, current)
        review_state$rejected <- intersect(review_state$rejected, current)
        valid <- intersect(names(review_state$amended_data), current)
        review_state$amended_data <- review_state$amended_data[valid]
      })
    })
```

Note: `isolate()` prevents reactive loop — reads of `review_state$approved` inside `isolate` don't create dependencies.

### Fix 8 (IMPORTANT): Debounce `conn_review_connections` observer

**File:** `guided_workflow.R`

Replace the broad observer with `bindEvent` on step entry:
```r
    observe({
      step <- current_step_reactive()
      if (!is.null(step) && step == 8) {
        conn_review_connections(build_unified_connections(isolate(workflow_state())$project_data))
      }
    }) |> bindEvent(current_step_reactive())
```

### Fix 9 (IMPORTANT): Improve Excel formula sanitization

**File:** `guided_workflow_export.R`

Replace the notes-only sanitization with a comprehensive helper applied to all text columns:
```r
      sanitize_excel_text <- function(x) {
        gsub("^[=+\\-@\t\r\n]+", "", as.character(x))
      }
      if (!is.null(conn_props)) {
        for (col in c("from", "to", "notes")) {
          if (col %in% names(conn_props)) {
            conn_props[[col]] <- sanitize_excel_text(conn_props[[col]])
          }
        }
      }
```
