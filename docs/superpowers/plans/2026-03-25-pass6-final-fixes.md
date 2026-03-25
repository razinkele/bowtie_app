# Pass 6 Final Fixes — Formula Injection Gaps + Notification Accuracy + Logging

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix 2 remaining formula injection gaps in export/feedback modules, 3 notification/logging accuracy issues, and 3 medium polish items found in the sixth deep review pass.

**Architecture:** Move `sanitize_excel_text` to a shared location (`utils.R`) so all export modules can use it. Apply it to the 2 unprotected export paths. Fix notification counts and add logging to silent error handlers.

**Tech Stack:** R/Shiny, openxlsx

---

## File Map

| File | Fixes |
|------|-------|
| `utils.R` | 1 (shared sanitize function) |
| `guided_workflow_export.R` | 1 (remove inline def, use shared), 5 (add logging) |
| `server_modules/export_module.R` | 2 (sanitize CSV/Excel exports) |
| `server_modules/feedback_module.R` | 3 (sanitize feedback CSV) |
| `guided_workflow_connection_review.R` | 4 (notification count), 6 (element_selections fallback) |
| `server_modules/report_generation_module.R` | 7 (escape e$message) |

---

### Fix 1 (CRITICAL): Move `sanitize_excel_text` to shared `utils.R`

**Problem:** `sanitize_excel_text` is defined inline in `guided_workflow_export.R` but needed by `export_module.R` and `feedback_module.R` too.

**Files:** `utils.R`, `guided_workflow_export.R`

- [ ] **Step 1: Add `sanitize_excel_text` to `utils.R`**

At the end of `utils.R` (before any final logging), add:

```r
#' Sanitize text for Excel/CSV export against formula injection (OWASP)
#' Prefixes cells starting with =, +, -, @, tab, CR, LF with a single quote
#' @param x Character vector to sanitize
#' @return Sanitized character vector
sanitize_excel_text <- function(x) {
  if (is.null(x) || length(x) == 0) return(x)
  x <- as.character(x)
  x[is.na(x)] <- ""
  needs_prefix <- grepl("^[=+\\-@\t\r\n]", x)
  x[needs_prefix] <- paste0("'", x[needs_prefix])
  x
}
```

- [ ] **Step 2: Remove inline definition from `guided_workflow_export.R`**

Find `sanitize_excel_text <- function` at the top of `guided_workflow_export.R`. Remove the function definition (the calls to it remain — they'll use the shared version from utils.R which is loaded first via global.R).

- [ ] **Step 3: Commit**

```
git add utils.R guided_workflow_export.R
git commit -m "refactor: move sanitize_excel_text to shared utils.R for all export modules"
```

---

### Fix 2 (CRITICAL): Sanitize CSV/Excel exports in `export_module.R`

**Problem:** `downloadData` (CSV) and `downloadExcel` write user data without formula injection protection.

**File:** `server_modules/export_module.R`

- [ ] **Step 1: Sanitize before CSV write**

Find `output$downloadData` handler. Find the `write.csv` call. Before it, add:

```r
      # Sanitize against Excel/CSV formula injection
      text_cols <- names(data)[sapply(data, is.character)]
      for (col in text_cols) {
        data[[col]] <- sanitize_excel_text(data[[col]])
      }
```

- [ ] **Step 2: Sanitize before Excel write**

Find `output$downloadExcel` handler. Find the `write.xlsx` call. Before it, add the same sanitization block.

- [ ] **Step 3: Commit**

```
git add server_modules/export_module.R
git commit -m "fix: sanitize CSV/Excel exports in export_module against formula injection"
```

---

### Fix 3 (CRITICAL): Sanitize feedback CSV export

**Problem:** Feedback CSV export includes user-submitted Subject/Description/Email without sanitization.

**File:** `server_modules/feedback_module.R`

- [ ] **Step 1: Sanitize before `write.csv`**

Find `output$download_feedback_csv` handler. Find `write.csv(df, file, ...)`. Before it, add:

```r
      # Sanitize against formula injection
      text_cols <- names(df)[sapply(df, is.character)]
      for (col in text_cols) {
        df[[col]] <- sanitize_excel_text(df[[col]])
      }
```

- [ ] **Step 2: Commit**

```
git add server_modules/feedback_module.R
git commit -m "fix: sanitize feedback CSV export against formula injection"
```

---

### Fix 4 (IMPORTANT): Accurate notification count in batch approve

**Problem:** `approve_all_batch` and `approve_all_remaining` report `length(pending)` but skip element-excluded items.

**File:** `guided_workflow_connection_review.R`

- [ ] **Step 1: Track actual count in `approve_all_batch`**

Find the `approve_all_batch` handler. Add a counter inside the for loop:

```r
      approved_count <- 0L
      for (k in pending) {
        # ... existing row lookup + skip logic ...
        if (skip) next
        review_state$approved <- union(review_state$approved, k)
        # ... amended_data ...
        approved_count <- approved_count + 1L
      }
      skipped <- length(pending) - approved_count
      msg <- paste(approved_count, "connections approved")
      if (skipped > 0) msg <- paste0(msg, " (", skipped, " excluded items skipped)")
      showNotification(msg, type = "message", duration = 3)
```

- [ ] **Step 2: Same fix in `approve_all_remaining`**

Apply the identical counter pattern.

- [ ] **Step 3: Commit**

```
git add guided_workflow_connection_review.R
git commit -m "fix: accurate notification count in batch approve — reports actual vs skipped"
```

---

### Fix 5 (IMPORTANT): Add logging to Connection Risk Assessment tryCatch

**Problem:** The `tryCatch` for the Connection Risk Assessment Excel sheet silently swallows all errors with `error = function(e) NULL`.

**File:** `guided_workflow_export.R`

- [ ] **Step 1: Add logging to error handler**

Find the Connection Risk Assessment `tryCatch` block. Replace `error = function(e) NULL` with:

```r
      }, error = function(e) {
        log_warning(paste("[EXPORT] Connection Risk Assessment sheet skipped:", e$message))
        NULL
      })
```

- [ ] **Step 2: Commit**

```
git add guided_workflow_export.R
git commit -m "fix: log Connection Risk Assessment export errors instead of silent swallow"
```

---

### Fix 6 (IMPORTANT): Safe fallback when `element_selections_reactive()` fails

**Problem:** If `element_selections_reactive()` throws, `elements` becomes NULL and ALL exclusion checks are bypassed — connections get approved without filtering.

**File:** `guided_workflow_connection_review.R`

- [ ] **Step 1: Add logging + abort on failure in `approve_all_batch`**

Find the `tryCatch(element_selections_reactive(), ...)` in `approve_all_batch`. Replace:

```r
      elements <- tryCatch(element_selections_reactive(), error = function(e) NULL)
```

With:

```r
      elements <- tryCatch(element_selections_reactive(), error = function(e) {
        log_warning(paste("[REVIEW] Cannot read element selections:", e$message))
        NULL
      })
      if (is.null(elements)) {
        showNotification("Cannot verify element exclusions. No connections approved.", type = "warning", duration = 4)
        return()
      }
```

- [ ] **Step 2: Same fix in `approve_all_remaining`**

- [ ] **Step 3: Commit**

```
git add guided_workflow_connection_review.R
git commit -m "fix: abort batch approve if element selections unavailable, prevent silent exclusion bypass"
```

---

### Fix 7 (MEDIUM): Escape `e$message` in report HTML error fallbacks

**File:** `server_modules/report_generation_module.R`

- [ ] **Step 1: Find both error fallback `writeLines` calls**

Find lines where `e$message` is written into HTML (search for `Report Generation Error`). Apply `htmltools::htmlEscape()`:

```r
# For HTML context (downloadHTML fallback):
writeLines(paste0("<html><body><h1>Report Generation Error</h1><p>",
                  htmltools::htmlEscape(e$message),
                  "</p></body></html>"), file)

# For text context (downloadWord fallback):
writeLines(paste("Report Generation Error:", e$message), file)  # Text file, no HTML escape needed
```

- [ ] **Step 2: Commit**

```
git add server_modules/report_generation_module.R
git commit -m "fix: escape error messages in HTML report fallbacks"
```

---

## Execution Order

| # | Fix | Effort | Severity |
|---|-----|--------|----------|
| 1 | Shared sanitize_excel_text in utils.R | Small | Critical (prerequisite) |
| 2 | Sanitize export_module CSV/Excel | Small | Critical |
| 3 | Sanitize feedback CSV | Small | Critical |
| 4 | Accurate batch approve notification count | Small | Important |
| 5 | Connection Risk Assessment export logging | 1 line | Important |
| 6 | Abort batch approve on element_selections failure | Small | Important |
| 7 | Escape e$message in report fallbacks | Small | Medium |

**Note:** Fix 1 must be done FIRST since Fixes 2 and 3 depend on `sanitize_excel_text` being available in `utils.R`.
