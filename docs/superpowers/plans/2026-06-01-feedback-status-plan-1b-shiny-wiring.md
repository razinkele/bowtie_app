# Feedback Status — Plan 1b (Shiny Wiring) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax. Plan 1a (`feedback_storage.R` + `feedback_status_cli.R`) is already implemented, committed, and green — this plan builds on it.

**Goal:** Surface feedback status in the Shiny app — admins can view/filter/change status; submitters see a status badge on their own items (via localStorage); new submissions record `status="open"`.

**Architecture:** Wire the existing pure-R `feedback_storage.R` into the Shiny `feedback_module.R`: reduce the in-module `load_all_feedback()` to a thin wrapper over `list_feedback()`, add a status column/filter and an admin status-edit panel (server-side gated, with a symmetric stale-write guard), add status badges to the submitter sidebar filtered by browser-stored ids, and add a small JS named-handler pair for the localStorage id list.

**Tech Stack:** R Shiny, DT, bslib/Bootstrap 5, vanilla JS custom message handlers. Builds on Plan 1a's storage layer.

**Reference spec:** `docs/superpowers/specs/2026-05-31-feedback-status-tracking-and-resolver-skill-design.md` (Part A3, A4) and Plan 1a's "Hand-off notes" section.

**Branch:** `feat/feedback-status-tracking` (continue on it).

---

## Files modified

| File | Change |
|------|--------|
| `global.R` | source `feedback_storage.R` (after `utils.R`, ~line 101) |
| `server_modules/feedback_module.R` | use `feedback_dir_default()`; thin `load_all_feedback()` wrapper; `status="open"` + `feedback_store_id` push on submit; `displayedFeedback` reactiveVal; status filter; admin status-edit panel observer (gated + stale-guard); status badges; localStorage-filtered sidebar; status counts |
| `ui_content_sections.R` | status filter `selectInput`; status-edit panel card; (Status column comes from the data) |
| `www/js/deep-ocean-interactions.js` | `feedback_store_id` handler + `shiny:connected` read of `bowtie_feedback_ids` → `Shiny.setInputValue("feedback_my_ids", …)` |

## Reality check (verified against the committed code)

- `feedback_storage.R` exposes (Plan 1a, committed): `feedback_root()`, `feedback_dir_default()`, `read_feedback(id, feedback_dir)`, `list_feedback(status=NULL, feedback_dir)` returning the 14-column frame `ID,Timestamp,Type,Area,Priority,Status,Subject,Description,Email,Version,Resolution_Note,Resolved_By,Resolved_At,Resolved_Version`, and `update_feedback_status(id, new_status, note="", resolved_by="", version=NULL, feedback_dir)` returning `list(success, message, record)`. Constants `VALID_FEEDBACK_STATUSES`, `FEEDBACK_ID_PATTERN`.
- `feedback_module.R` (current): `feedback_dir <- "data/feedback"` (line ~14); submit handler builds the record (~line 33, no `status`); `load_all_feedback()` closure builds a 9-col frame truncating Description to 200 (~lines 130-158); admin table render `output$feedback_admin_table` with filters for type/priority (~lines 190-223); `recent_feedback_list` filters by `session_id` (~line 93); CSV export calls `load_all_feedback()` (~line 235); `is_feedback_admin()` closure (~line 12).
- `ui_content_sections.R::get_feedback_content()` (lines 910-1043): filters row has type + priority `selectInput`s + summary stats; `DT::DTOutput("feedback_admin_table")`.
- `global.R`: `source("utils.R")` at line 101; `source("server_modules/feedback_module.R")` at line 226.
- `deep-ocean-interactions.js`: custom handlers registered near line 543 (the `eval` handler); `Shiny.setInputValue('current_color_theme', …, {priority:'event'})` pattern at line 68; `localStorage.getItem/setItem` at lines 34/63.

> **Notification caveat (project memory):** `showNotification` only accepts types `"default"`,`"message"`,`"warning"`,`"error"` — NOT `"success"`/`"info"`. This plan uses `renderUI` Bootstrap alerts for status messages (matching the existing module), so it sidesteps that entirely. Do not introduce `showNotification(type="success")`.

---

## Task 1: Source `feedback_storage.R` and point the module at `feedback_dir_default()`

**Files:**
- Modify: `global.R` (~line 101)
- Modify: `server_modules/feedback_module.R` (~line 14)

- [ ] **Step 1: Add the source line to `global.R`**

Find (line ~101):
```r
source("utils.R")
source("ui_components.R")  # UI component library for enhanced UX
```
Change to:
```r
source("utils.R")
source("feedback_storage.R")  # pure-R feedback status/storage layer (Plan 1a)
source("ui_components.R")  # UI component library for enhanced UX
```

- [ ] **Step 2: Point the module's `feedback_dir` at the shared resolver**

In `server_modules/feedback_module.R`, find (~line 14):
```r
  feedback_dir <- "data/feedback"
```
Change to:
```r
  feedback_dir <- feedback_dir_default()  # shared resolver (Plan 1a) so UI + CLI agree
```

- [ ] **Step 3: Verify sourcing order and availability**

Run: `Rscript -e "cat(grep('feedback_storage', readLines('global.R')), grep('feedback_module', readLines('global.R')))"`
Expected: the `feedback_storage` line number is smaller than the `feedback_module` line number (sourced first).

Run: `Rscript -e "source('feedback_storage.R'); cat(is.function(feedback_dir_default), exists('list_feedback'))"`
Expected: `TRUE TRUE`.

- [ ] **Step 4: Confirm the app file still parses**

Run: `Rscript -e "invisible(parse('server_modules/feedback_module.R')); invisible(parse('global.R')); cat('parse OK')"`
Expected: `parse OK`.

- [ ] **Step 5: Commit**

```bash
git add global.R server_modules/feedback_module.R
git commit -m "feat(feedback): wire feedback_storage into app; use shared feedback_dir

Co-Authored-By: Claude Opus 4.8 (1M context) <noreply@anthropic.com>"
```

---

## Task 2: Reduce `load_all_feedback()` to a thin wrapper over `list_feedback()`

**Files:**
- Modify: `server_modules/feedback_module.R` (the `load_all_feedback` closure, ~lines 130-158)

This removes the second JSON parser (single source of truth) and adds the `Status` + resolution columns to the admin table and CSV export automatically. Description is truncated to 200 for the table view only (the spec requires resolution notes to NOT be truncated — they aren't, only `Description` is).

- [ ] **Step 1: Replace the loader closure**

Find the entire `load_all_feedback <- function() { ... }` closure (from `# Helper to load all feedback as a data frame` through its closing `}`, ~lines 129-158) and replace it with:

```r
  # Helper to load all feedback as a data frame (thin wrapper over the shared
  # storage layer — single source of truth). Adds nothing the storage layer
  # doesn't already provide except UI-only Description truncation.
  load_all_feedback <- function() {
    df <- list_feedback(feedback_dir = feedback_dir)
    if (nrow(df) == 0) return(df)
    df$Description <- substr(df$Description, 1, 200)  # table view only; full text stays on disk
    df
  }
```

- [ ] **Step 2: Confirm parse + that the wrapper returns the Status column**

Run: `Rscript -e "invisible(parse('server_modules/feedback_module.R')); cat('parse OK')"`
Expected: `parse OK`.

Run (proves the wrapper's delegate yields Status; uses a temp dir, no Shiny needed):
```
Rscript -e "source('feedback_storage.R'); d<-tempfile(); dir.create(d); writeLines('{\"id\":\"FB-20260324-154354-6373\",\"status\":\"resolved\",\"subject\":\"s\",\"description\":\"x\"}', file.path(d,'FB-20260324-154354-6373.json')); df<-list_feedback(feedback_dir=d); cat('Status' %in% names(df), df\$Status)"
```
Expected: `TRUE resolved`.

- [ ] **Step 3: Commit**

```bash
git add server_modules/feedback_module.R
git commit -m "feat(feedback): load_all_feedback delegates to list_feedback (single loader)

Co-Authored-By: Claude Opus 4.8 (1M context) <noreply@anthropic.com>"
```

---

## Task 3: Record `status="open"` on submit and push the id to the browser

**Files:**
- Modify: `server_modules/feedback_module.R` (the submit `observeEvent`, ~lines 33-65)

- [ ] **Step 1: Add `status` to the record**

In the `observeEvent(input$submit_feedback, …)` handler, find the `feedback <- list(` record construction (~line 33) and add a `status` field. Find:
```r
      priority = input$feedback_priority %||% "medium",
      email = trimws(input$feedback_email %||% ""),
      app_version = if (exists("APP_VERSION")) APP_VERSION else "unknown",
      session_id = substr(session$token, 1, 8)
    )
```
Change to:
```r
      priority = input$feedback_priority %||% "medium",
      email = trimws(input$feedback_email %||% ""),
      app_version = if (exists("APP_VERSION")) APP_VERSION else "unknown",
      session_id = substr(session$token, 1, 8),
      status = "open"  # self-describing on disk (read-time default covers legacy files)
    )
```

- [ ] **Step 2: Push the new id to the browser after a successful save**

Still in the submit handler, find the success path where the form is cleared (after `writeLines(...)`, near the `log_info(...)` success line ~52). Immediately after the `log_info(paste("[FEEDBACK] Saved:", ...))` line, add:
```r
      # Record this id in the browser so the submitter sees its status later
      # (across sessions — the session_id filter alone resets every session).
      session$sendCustomMessage("feedback_store_id", feedback$id)
```

- [ ] **Step 3: Parse check + commit**

Run: `Rscript -e "invisible(parse('server_modules/feedback_module.R')); cat('parse OK')"`
Expected: `parse OK`.

```bash
git add server_modules/feedback_module.R
git commit -m "feat(feedback): record status=open on submit; push id to browser store

Co-Authored-By: Claude Opus 4.8 (1M context) <noreply@anthropic.com>"
```

---

## Task 4: Add the JS named-handler pair for the localStorage id list

**Files:**
- Modify: `www/js/deep-ocean-interactions.js` (after the `eval` handler, ~line 549)

- [ ] **Step 1: Add the two handlers**

Find (~lines 542-549):
```js
    // Custom message handler for theme JavaScript
    Shiny.addCustomMessageHandler('eval', function(message) {
      try {
        eval(message.code);
      } catch (e) {
        console.error('[Deep Ocean Theme] Eval error:', e);
      }
    });
```
Immediately after that block, add:
```js
    // Feedback: persist submitted ids in localStorage so the submitter can see
    // their items' status across sessions (the server session_id resets each session).
    Shiny.addCustomMessageHandler('feedback_store_id', function(id) {
      try {
        var key = 'bowtie_feedback_ids';
        var ids = JSON.parse(localStorage.getItem(key) || '[]');
        if (Array.isArray(ids) && ids.indexOf(id) === -1) {
          ids.push(id);
          localStorage.setItem(key, JSON.stringify(ids));
        }
        Shiny.setInputValue('feedback_my_ids', ids, {priority: 'event'});
      } catch (e) {
        console.error('[Feedback] store id error:', e);
      }
    });
```

- [ ] **Step 2: Send the stored ids to the server on connect**

Find the Shiny busy/idle handlers added just below (~lines 551-558):
```js
    // Add loading state animations
    $(document).on('shiny:busy', function() {
      document.body.classList.add('shiny-busy-state');
    });
```
Immediately BEFORE that `// Add loading state animations` block, add:
```js
    // On (re)connect, hand the server this browser's known feedback ids.
    $(document).on('shiny:connected', function() {
      try {
        var ids = JSON.parse(localStorage.getItem('bowtie_feedback_ids') || '[]');
        Shiny.setInputValue('feedback_my_ids', ids, {priority: 'event'});
      } catch (e) {
        Shiny.setInputValue('feedback_my_ids', [], {priority: 'event'});
      }
    });
```

- [ ] **Step 3: Lint-check the JS (syntax) and commit**

Run: `node --check www/js/deep-ocean-interactions.js && echo "js OK"` (if `node` is available; otherwise visually confirm balanced braces).
Expected: `js OK` (or skip if no node — the patterns mirror existing handlers).

```bash
git add www/js/deep-ocean-interactions.js
git commit -m "feat(feedback): JS handlers to persist submitted ids in localStorage

Co-Authored-By: Claude Opus 4.8 (1M context) <noreply@anthropic.com>"
```

---

## Task 5: Status filter + Status column in the admin table; capture the displayed frame

**Files:**
- Modify: `ui_content_sections.R` (filters row, ~lines 1021-1037)
- Modify: `server_modules/feedback_module.R` (`feedback_admin_table` render + a new `displayedFeedback` reactiveVal)

- [ ] **Step 1: Add the status filter to the UI**

In `ui_content_sections.R::get_feedback_content()`, find the filters `fluidRow` (~line 1021) containing the type and priority `selectInput`s. The current layout is `column(3, type)`, `column(3, priority)`, `column(6, summary)`. Change the summary column to width 3 and insert a status filter. Find:
```r
          column(3,
            selectInput("filter_feedback_priority", "Filter by Priority",
              choices = c("All" = "all", "Critical" = "critical", "High" = "high",
                          "Medium" = "medium", "Low" = "low"),
              width = "100%")
          ),
          column(6, class = "text-end pt-4",
            uiOutput("feedback_summary_stats")
          )
```
Change to:
```r
          column(3,
            selectInput("filter_feedback_priority", "Filter by Priority",
              choices = c("All" = "all", "Critical" = "critical", "High" = "high",
                          "Medium" = "medium", "Low" = "low"),
              width = "100%")
          ),
          column(3,
            selectInput("filter_feedback_status", "Filter by Status",
              choices = c("All" = "all", "Open" = "open", "In Progress" = "in_progress",
                          "Resolved" = "resolved", "Won't Fix" = "wont_fix",
                          "Duplicate" = "duplicate"),
              width = "100%")
          ),
          column(3, class = "text-end pt-4",
            uiOutput("feedback_summary_stats")
          )
```

- [ ] **Step 2: Update the admin table render to apply the status filter and capture the displayed frame**

In `feedback_module.R`, first add a `displayedFeedback` reactiveVal near the other reactiveVal (find `feedback_data <- reactiveVal(data.frame())`, ~line 161) and add right after it:
```r
  displayedFeedback <- reactiveVal(data.frame())  # exact post-filter frame shown in the admin DT
```

Then in `output$feedback_admin_table <- DT::renderDT({ ... })` (~line 190), find the filter block:
```r
    priority_filter <- input$filter_feedback_priority
    if (!is.null(priority_filter) && priority_filter != "all") {
      df <- df[df$Priority == priority_filter, , drop = FALSE]
    }

    if (nrow(df) == 0) return(NULL)
```
Change to:
```r
    priority_filter <- input$filter_feedback_priority
    if (!is.null(priority_filter) && priority_filter != "all") {
      df <- df[df$Priority == priority_filter, , drop = FALSE]
    }
    status_filter <- input$filter_feedback_status
    if (!is.null(status_filter) && status_filter != "all") {
      df <- df[df$Status == status_filter, , drop = FALSE]
    }

    displayedFeedback(df)  # capture exactly what the table shows (for row->id mapping)
    if (nrow(df) == 0) {
      return(DT::datatable(data.frame(Message = "No feedback matches these filters."),
                           rownames = FALSE, options = list(dom = "t")))
    }
```

- [ ] **Step 3: Fix the DT column-index references for the inserted Status column**

The new column order inserts `Status` at index 5 (0-based), shifting `Subject`/`Description`. In the same `DT::datatable(...)` call, find the `columnDefs` (~line 212):
```r
        columnDefs = list(
          list(width = "80px", targets = c(0)),
          list(width = "120px", targets = c(1)),
          list(width = "300px", targets = c(6))
        )
```
Change to (Status narrow at 5; Description wide moved 6→7):
```r
        columnDefs = list(
          list(width = "80px", targets = c(0)),
          list(width = "120px", targets = c(1)),
          list(width = "90px", targets = c(5)),
          list(width = "300px", targets = c(7))
        )
```
(The `order = list(list(1, "desc"))` on Timestamp stays correct — Timestamp is still index 1.)

- [ ] **Step 4: Parse check + commit**

Run: `Rscript -e "invisible(parse('server_modules/feedback_module.R')); invisible(parse('ui_content_sections.R')); cat('parse OK')"`
Expected: `parse OK`.

```bash
git add server_modules/feedback_module.R ui_content_sections.R
git commit -m "feat(feedback): admin status filter + Status column + displayedFeedback capture

Co-Authored-By: Claude Opus 4.8 (1M context) <noreply@anthropic.com>"
```

---

## Task 6: Admin status-edit panel (UI + gated server observer with stale-write guard)

**Files:**
- Modify: `ui_content_sections.R` (add the panel card below the table)
- Modify: `server_modules/feedback_module.R` (add the observer + status message output)

- [ ] **Step 1: Add the status-edit panel UI**

In `ui_content_sections.R::get_feedback_content()`, find the admin card's `card-body` containing `DT::DTOutput("feedback_admin_table")` (~line 1038). Immediately AFTER the `DT::DTOutput("feedback_admin_table")` line (still inside the `card-body` div), add:
```r
        ,
        # Admin status-edit panel (shown when a row is selected; admin-gated server-side)
        uiOutput("feedback_status_editor"),
        uiOutput("feedback_admin_status")
```

- [ ] **Step 2: Add the editor UI render, the update observer, and status message**

In `feedback_module.R`, add the following inside `feedback_module_server(...)` (anywhere after `displayedFeedback` is defined; e.g. just before the closing `bowtie_log("Feedback module initialized", ...)` line ~248):

```r
  # Status-edit panel: renders when an admin selects a table row.
  output$feedback_status_editor <- renderUI({
    if (!is_feedback_admin()) return(NULL)
    sel <- input$feedback_admin_table_rows_selected
    df <- displayedFeedback()
    if (is.null(sel) || length(sel) != 1 || nrow(df) < sel) return(NULL)
    row <- df[sel, , drop = FALSE]
    div(class = "card mt-3 border-warning",
      div(class = "card-header bg-warning", icon("pen"), " Update status — ",
          tags$code(row$ID), " ", tags$strong(row$Subject)),
      div(class = "card-body",
        selectInput("feedback_new_status", "New status",
          choices = c("Open" = "open", "In Progress" = "in_progress",
                      "Resolved" = "resolved", "Won't Fix" = "wont_fix",
                      "Duplicate" = "duplicate"),
          selected = row$Status, width = "100%"),
        textAreaInput("feedback_resolution_note", "Resolution note", rows = 3, width = "100%"),
        actionButton("feedback_update_status", tagList(icon("save"), " Update status"),
                     class = "btn-warning")
      )
    )
  })

  observeEvent(input$feedback_update_status, {
    if (!is_feedback_admin()) return()  # server-side authz (render-gating is not enough)
    sel <- input$feedback_admin_table_rows_selected
    df <- displayedFeedback()
    if (is.null(sel) || length(sel) != 1 || nrow(df) < sel) return()
    id <- df[sel, "ID"]
    seen <- df[sel, "Status"]  # the status the admin is currently looking at

    # Stale-write guard (symmetric with the skill): re-read disk and compare to the
    # status the admin was shown. If it changed underneath, abort and ask to refresh.
    current <- read_feedback(id, feedback_dir = feedback_dir)
    if (!is.null(current) && nzchar(seen) && !identical(current$status, seen)) {
      output$feedback_admin_status <- renderUI(
        div(class = "alert alert-warning mt-2",
            icon("exclamation-triangle"),
            sprintf(" Item changed externally (now: %s). Refresh and re-review.", current$status)))
      return()
    }

    res <- update_feedback_status(
      id, input$feedback_new_status,
      note = input$feedback_resolution_note %||% "",
      resolved_by = current_user$username %||% "admin"
    )
    if (isTRUE(res$success)) {
      feedback_data(load_all_feedback())          # refresh table data
      DT::selectRows(DT::dataTableProxy("feedback_admin_table"), NULL)  # clear selection
      output$feedback_admin_status <- renderUI(
        div(class = "alert alert-success mt-2", icon("check-circle"), " ", res$message))
    } else {
      output$feedback_admin_status <- renderUI(
        div(class = "alert alert-danger mt-2", icon("exclamation-circle"), " ", res$message))
    }
  })
```

- [ ] **Step 3: Parse check + commit**

Run: `Rscript -e "invisible(parse('server_modules/feedback_module.R')); invisible(parse('ui_content_sections.R')); cat('parse OK')"`
Expected: `parse OK`.

```bash
git add server_modules/feedback_module.R ui_content_sections.R
git commit -m "feat(feedback): admin status-edit panel with server-side gate + stale-write guard

Co-Authored-By: Claude Opus 4.8 (1M context) <noreply@anthropic.com>"
```

---

## Task 7: Status badge in the submitter sidebar (localStorage-filtered) + status counts

**Files:**
- Modify: `server_modules/feedback_module.R` (`recent_feedback_list` ~lines 76-123; `feedback_summary_stats` ~lines 170-187)

- [ ] **Step 1: Filter the sidebar by localStorage ids and add a status badge**

In `output$recent_feedback_list <- renderUI({ ... })`, find the per-file session filter (~line 93):
```r
        fb <- jsonlite::fromJSON(readLines(f, warn = FALSE))
        # Only show current session's feedback in sidebar
        if (!is.null(fb$session_id) && fb$session_id != substr(session$token, 1, 8)) return(NULL)
```
Change to:
```r
        fb <- jsonlite::fromJSON(readLines(f, warn = FALSE))
        # Show items this browser submitted (localStorage ids), falling back to the
        # current session's id for the very first visit before any id is stored.
        my_ids <- input$feedback_my_ids
        is_mine <- if (!is.null(my_ids) && length(my_ids) > 0) {
          !is.null(fb$id) && fb$id %in% my_ids
        } else {
          !is.null(fb$session_id) && fb$session_id == substr(session$token, 1, 8)
        }
        if (!isTRUE(is_mine)) return(NULL)
```

Then, in the same lambda, find the `div(class = "border-bottom pb-2 mb-2", ...)` that renders the item (~line 106) and add a status badge. Find:
```r
        div(class = "border-bottom pb-2 mb-2",
          div(type_badge, " ", priority_badge),
          tags$strong(fb$subject),
          br(),
          tags$small(class = "text-muted", fb$timestamp)
        )
```
Change to:
```r
        status_val <- if (is.null(fb$status) || length(fb$status) != 1 || !nzchar(fb$status)) "open" else fb$status
        status_badge <- switch(status_val,
          "resolved"    = tags$span(class = "badge bg-success", "Resolved"),
          "in_progress" = tags$span(class = "badge bg-primary", "In Progress"),
          "wont_fix"    = tags$span(class = "badge bg-secondary", "Won't Fix"),
          "duplicate"   = tags$span(class = "badge bg-secondary", "Duplicate"),
          tags$span(class = "badge bg-light text-dark", "Open")
        )
        div(class = "border-bottom pb-2 mb-2",
          div(type_badge, " ", priority_badge, " ", status_badge),
          tags$strong(fb$subject),
          br(),
          tags$small(class = "text-muted", fb$timestamp)
        )
```
(Note: the badge label comes from the validated `switch()`, never the raw stored string — no XSS via status. `resolution_note`/`resolved_by` are NOT rendered here, only the badge.)

- [ ] **Step 2: Add open/in_progress/resolved counts to the summary stats**

In `output$feedback_summary_stats <- renderUI({ ... })`, find the existing counts (~line 176):
```r
    n_critical <- sum(df$Priority == "critical")
    n_high <- sum(df$Priority == "high")
    tagList(
```
Change to:
```r
    n_critical <- sum(df$Priority == "critical")
    n_high <- sum(df$Priority == "high")
    n_open <- sum(df$Status == "open")
    n_inprog <- sum(df$Status == "in_progress")
    n_resolved <- sum(df$Status == "resolved")
    tagList(
```
Then find the closing of that `tagList(...)` (the last badge before `)`) and add three status badges. Find the last line before the `tagList` closes (the `n_high` badge line ~185):
```r
      if (n_high > 0) tags$span(class = "badge bg-warning me-1", paste(n_high, "high"))
    )
```
Change to:
```r
      if (n_high > 0) tags$span(class = "badge bg-warning me-1", paste(n_high, "high")),
      if (n_open > 0) tags$span(class = "badge bg-light text-dark me-1", paste(n_open, "open")),
      if (n_inprog > 0) tags$span(class = "badge bg-primary me-1", paste(n_inprog, "in progress")),
      if (n_resolved > 0) tags$span(class = "badge bg-success me-1", paste(n_resolved, "resolved"))
    )
```

- [ ] **Step 3: Parse check + commit**

Run: `Rscript -e "invisible(parse('server_modules/feedback_module.R')); cat('parse OK')"`
Expected: `parse OK`.

```bash
git add server_modules/feedback_module.R
git commit -m "feat(feedback): submitter status badge (localStorage-filtered) + status counts

Co-Authored-By: Claude Opus 4.8 (1M context) <noreply@anthropic.com>"
```

---

## Task 8: End-to-end manual + Playwright verification (authoritative)

Shiny reactives/UI and the localStorage round-trip can't be meaningfully unit-tested here, so this task is the real verification gate. Use the project `launch-app` skill (or `Rscript start_app.R`) and Playwright. Log in as an admin user for the admin steps.

- [ ] **Step 1: App starts cleanly**

Launch the app. Expected: no startup error; the Feedback tab renders. Confirm the log shows `Feedback module initialized` and no error about `feedback_dir_default`/`list_feedback` (proves Task 1 sourcing order).

- [ ] **Step 2: Submit → badge + localStorage**

On the Feedback tab, submit a bug (subject+description). Expected: success alert with a `FB-…` reference; the "Recent Submissions" sidebar shows the item with an **Open** badge. In DevTools console: `JSON.parse(localStorage.getItem('bowtie_feedback_ids'))` includes the new id.

- [ ] **Step 3: Admin sees Status column + filter**

As admin, scroll to "All Feedback". Expected: a **Status** column; a "Filter by Status" dropdown; filtering to `open` shows only open items; filtering to `resolved` on a fresh queue shows the "No feedback matches these filters." placeholder (not a blank).

- [ ] **Step 4: Admin resolves an item**

Select the submitted row. Expected: the status-edit panel appears with the id/subject, status preset to `Open`. Set status to `Resolved`, add a note, click "Update status". Expected: green success alert; the row's resolution is written (verify with `Rscript -e "source('feedback_storage.R'); print(read_feedback('<id>'))"` — `status=="resolved"`, the note in `resolution_note`, a line in `resolution_log`); selection clears.

- [ ] **Step 5: Submitter sees "Resolved" across a session**

Reload the page (new Shiny session). Expected: the sidebar still shows the submitted item (localStorage-driven, not session token) now with a **Resolved** badge. This proves the loop the spec's headline feature requires.

- [ ] **Step 6: Stale-write guard**

As admin, select an item. In a separate terminal, change its status on disk: write a note file and run `Rscript feedback_status_cli.R <id> in_progress <note_file> tester`. Back in the app, without refreshing, click "Update status". Expected: amber "Item changed externally (now: in_progress). Refresh and re-review." alert — no clobber.

- [ ] **Step 7: Non-admin cannot edit**

Log in as a non-admin (or default user). Expected: the "All Feedback" table is visible but redacted (no Email or resolution columns, no CSV data) and selecting a row shows the read-only status panel ("Only admins can change status") instead of the edit controls; the submit form + sidebar still work. (Server-side `is_feedback_admin()` checks keep email, resolution details, CSV export and status updates protected even if the UI is bypassed.)

- [ ] **Step 8: Full suite still green (no regressions)**

Run: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-status.R')"` → still passes.
Run the broader feedback test if present: `Rscript -e "testthat::test_file('tests/testthat/test-feedback-fixes.R')"` → still passes (no regressions from the module changes).

- [ ] **Step 9: Commit any verification fixes**

If Steps 1–8 surfaced fixes, commit them with a clear message (and the `Co-Authored-By` trailer). If nothing changed, skip.

---

## Acceptance criteria (Plan 1b complete when all true)

- [ ] App starts; Feedback tab renders; `load_all_feedback` delegates to `list_feedback` (no second JSON parser).
- [ ] New submissions write `status="open"` on disk and push the id to `localStorage`.
- [ ] Admin table shows a `Status` column + status filter; empty filter shows a placeholder, not a blank.
- [ ] Admin status-edit panel changes status via `update_feedback_status`, is server-side admin-gated, clears selection on success, and refuses a stale write.
- [ ] Submitter sidebar shows a status badge for this browser's items and survives a session reload (localStorage), never rendering `resolution_note`/`resolved_by`.
- [ ] No `showNotification(type="success"/"info")` introduced; status messages use Bootstrap alert `renderUI`.
- [ ] `tests/testthat/test-feedback-status.R` still green; no regression in `test-feedback-fixes.R`.

## Notes for the implementer

- **Sequential tasks** (shared files). Do not parallelize.
- All `Run:`/`git` commands assume **cwd = repo root**.
- End every commit message with `Co-Authored-By: Claude Opus 4.8 (1M context) <noreply@anthropic.com>`. Do not use `--no-verify` unless the hook fails for an unrelated reason.
- **OneDrive caveat:** if any git command fails with `mmap failed: Invalid argument`, the `.git` packs were dehydrated — stop and report; do not thrash. (See the project memory `onedrive-git-mmap-failure`.)
- Tasks 1-7 are exact code edits with parse-check + commit. Task 8 is the authoritative behavioral gate (manual/Playwright) — do not claim Plan 1b done without it.
- The `eval` custom-message handler still exists in the JS on this branch (the eval-refactor WIP is stashed, not merged). The new feedback handlers are independent of it; leave `eval` alone.
