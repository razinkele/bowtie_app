# =============================================================================
# Feedback Module
# server_modules/feedback_module.R
# =============================================================================
# Handles user feedback submission and storage
# Feedback saved as JSON files in data/feedback/
# =============================================================================

feedback_module_server <- function(input, output, session, current_user = NULL) {

  # Admin-only gate for feedback viewing/export (contains user PII: emails, messages)
  is_feedback_admin <- function() !is.null(current_user) && identical(current_user$role, "admin")

  feedback_dir <- feedback_dir_default()  # shared resolver (Plan 1a) so UI + CLI agree
  if (!dir.exists(feedback_dir)) {
    dir.create(feedback_dir, recursive = TRUE, showWarnings = FALSE)
  }

  # Submit feedback
  observeEvent(input$submit_feedback, {
    subject <- trimws(input$feedback_subject %||% "")
    description <- trimws(input$feedback_description %||% "")

    if (nchar(subject) == 0 || nchar(description) == 0) {
      output$feedback_status <- renderUI({
        div(class = "alert alert-warning mt-2",
            icon("exclamation-triangle"), " Please fill in both Subject and Description.")
      })
      return()
    }

    # Build feedback record
    feedback <- list(
      id = paste0("FB-", format(Sys.time(), "%Y%m%d-%H%M%S"), "-", sample(1000:9999, 1)),
      timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
      type = input$feedback_type %||% "comment",
      area = input$feedback_area %||% "other",
      subject = subject,
      description = description,
      priority = input$feedback_priority %||% "medium",
      email = trimws(input$feedback_email %||% ""),
      app_version = if (exists("APP_VERSION")) APP_VERSION else "unknown",
      session_id = substr(session$token, 1, 8),
      status = "open"  # self-describing on disk (read-time default covers legacy files)
    )

    # Save as JSON
    tryCatch({
      file_name <- paste0(feedback$id, ".json")
      file_path <- file.path(feedback_dir, file_name)
      writeLines(jsonlite::toJSON(feedback, auto_unbox = TRUE, pretty = TRUE), file_path)

      log_info(paste("[FEEDBACK] Saved:", feedback$id, "-", feedback$type, "-", feedback$subject))

      # Record this id in the browser so the submitter sees its status later
      # (across sessions — the session_id filter alone resets every session).
      session$sendCustomMessage("feedback_store_id", feedback$id)

      # Clear form
      updateTextInput(session, "feedback_subject", value = "")
      updateTextAreaInput(session, "feedback_description", value = "")
      updateTextInput(session, "feedback_email", value = "")
      updateSelectInput(session, "feedback_type", selected = "bug")
      updateSelectInput(session, "feedback_priority", selected = "medium")

      output$feedback_status <- renderUI({
        div(class = "alert alert-success mt-2",
            icon("check-circle"), " Thank you! Your feedback has been submitted.",
            br(), tags$small(class = "text-muted", paste("Reference:", feedback$id)))
      })
    }, error = function(e) {
      log_error(paste("[FEEDBACK] Failed to save:", e$message))
      output$feedback_status <- renderUI({
        div(class = "alert alert-danger mt-2",
            icon("exclamation-circle"), " Failed to submit feedback. Please try again.")
      })
    })
  })

  # Show recent submissions from this session
  output$recent_feedback_list <- renderUI({
    input$submit_feedback  # re-trigger on new submission

    files <- list.files(feedback_dir, pattern = "\\.json$", full.names = TRUE)
    if (length(files) == 0) {
      return(tags$p(class = "text-muted", "No feedback submitted yet."))
    }

    # Sort by modification time, most recent first, show last 10
    file_info <- file.info(files)
    files <- files[order(file_info$mtime, decreasing = TRUE)]
    files <- head(files, 10)

    items <- lapply(files, function(f) {
      tryCatch({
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
        type_badge <- switch(fb$type,
          "bug" = tags$span(class = "badge bg-danger", "Bug"),
          "suggestion" = tags$span(class = "badge bg-info", "Suggestion"),
          "feature" = tags$span(class = "badge bg-success", "Feature"),
          tags$span(class = "badge bg-secondary", "Comment")
        )
        priority_badge <- switch(fb$priority,
          "critical" = tags$span(class = "badge bg-danger", "Critical"),
          "high" = tags$span(class = "badge bg-warning", "High"),
          "medium" = tags$span(class = "badge bg-info", "Medium"),
          tags$span(class = "badge bg-secondary", "Low")
        )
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
      }, error = function(e) {
        log_warning(paste("[FEEDBACK] Failed to parse:", basename(f), "-", e$message))
        NULL
      })
    })

    items <- Filter(Negate(is.null), items)
    if (length(items) == 0) {
      return(tags$p(class = "text-muted", "No feedback submitted yet."))
    }
    tagList(items)
  })

  # =========================================================================
  # ADMIN: Browse All Feedback
  # =========================================================================

  # Helper to load all feedback as a data frame (thin wrapper over the shared
  # storage layer — single source of truth). Adds nothing the storage layer
  # doesn't already provide except UI-only Description truncation.
  load_all_feedback <- function() {
    df <- list_feedback(feedback_dir = feedback_dir)
    if (nrow(df) == 0) return(df)
    df$Description <- substr(df$Description, 1, 200)  # table view only; full text stays on disk
    df
  }

  # Reactive to reload feedback data
  feedback_data <- reactiveVal(data.frame())
  displayedFeedback <- reactiveVal(data.frame())  # exact post-filter frame shown in the admin DT

  observe({
    input$submit_feedback
    input$refresh_feedback_table
    feedback_data(load_all_feedback())
  })

  # Summary stats (viewable by all users)
  output$feedback_summary_stats <- renderUI({
    df <- feedback_data()
    if (nrow(df) == 0) return(tags$span(class = "text-muted", "No feedback yet"))
    n_bugs <- sum(df$Type == "bug")
    n_suggestions <- sum(df$Type == "suggestion")
    n_features <- sum(df$Type == "feature")
    n_critical <- sum(df$Priority == "critical")
    n_high <- sum(df$Priority == "high")
    n_open <- sum(df$Status == "open")
    n_inprog <- sum(df$Status == "in_progress")
    n_resolved <- sum(df$Status == "resolved")
    tagList(
      tags$span(class = "badge bg-secondary me-1", paste(nrow(df), "total")),
      if (n_bugs > 0) tags$span(class = "badge bg-danger me-1", paste(n_bugs, "bugs")),
      if (n_suggestions > 0) tags$span(class = "badge bg-info me-1", paste(n_suggestions, "suggestions")),
      if (n_features > 0) tags$span(class = "badge bg-success me-1", paste(n_features, "features")),
      if (n_critical > 0) tags$span(class = "badge bg-danger me-1", paste(n_critical, "critical")),
      if (n_high > 0) tags$span(class = "badge bg-warning me-1", paste(n_high, "high")),
      if (n_open > 0) tags$span(class = "badge bg-light text-dark me-1", paste(n_open, "open")),
      if (n_inprog > 0) tags$span(class = "badge bg-primary me-1", paste(n_inprog, "in progress")),
      if (n_resolved > 0) tags$span(class = "badge bg-success me-1", paste(n_resolved, "resolved"))
    )
  })

  # Filtered feedback table (viewable by all; Email hidden from non-admins)
  output$feedback_admin_table <- DT::renderDT({
    df <- feedback_data()
    if (nrow(df) == 0) return(NULL)

    # Apply filters
    type_filter <- input$filter_feedback_type
    if (!is.null(type_filter) && type_filter != "all") {
      df <- df[df$Type == type_filter, , drop = FALSE]
    }
    priority_filter <- input$filter_feedback_priority
    if (!is.null(priority_filter) && priority_filter != "all") {
      df <- df[df$Priority == priority_filter, , drop = FALSE]
    }
    status_filter <- input$filter_feedback_status
    if (!is.null(status_filter) && status_filter != "all") {
      df <- df[df$Status == status_filter, , drop = FALSE]
    }

    displayedFeedback(df)  # capture full frame (for row->id mapping + the editor)
    if (nrow(df) == 0) {
      return(DT::datatable(data.frame(Message = "No feedback matches these filters."),
                           rownames = FALSE, options = list(dom = "t")))
    }

    # For non-admins, hide submitter PII (Email) and internal resolution detail
    # (notes / who/when resolved). They keep ID..Description + Status + Version.
    # All hidden columns are index >= 8, after the columnDefs targets (0,1,5,7),
    # so those remain valid.
    df_display <- df
    if (!is_feedback_admin()) {
      df_display[c("Email", "Resolution_Note", "Resolved_By",
                   "Resolved_At", "Resolved_Version")] <- NULL
    }
    DT::datatable(df_display,
      options = list(
        pageLength = 20,
        dom = "ftp",
        order = list(list(1, "desc")),
        columnDefs = list(
          list(width = "80px", targets = c(0)),
          list(width = "120px", targets = c(1)),
          list(width = "90px", targets = c(5)),
          list(width = "300px", targets = c(7))
        )
      ),
      rownames = FALSE,
      selection = "single",
      class = "cell-border stripe compact",
      filter = "top"
    )
  })

  # Download all feedback as CSV
  output$download_feedback_csv <- downloadHandler(
    filename = function() {
      paste0("feedback_export_", format(Sys.time(), "%Y%m%d_%H%M%S"), ".csv")
    },
    content = function(file) {
      if (!is_feedback_admin()) {  # admin-only export (PII)
        writeLines("Unauthorized", file)
        return()
      }
      df <- load_all_feedback()
      if (nrow(df) == 0) {
        writeLines("No feedback to export", file)
        return()
      }
      text_cols <- names(df)[sapply(df, is.character)]
      for (col in text_cols) {
        df[[col]] <- sanitize_excel_text(df[[col]])
      }
      write.csv(df, file, row.names = FALSE)
    }
  )

  # Status panel: renders for any user when a table row is selected. Admins get
  # the editable controls; non-admins see the current status read-only (marking
  # stays admin-only).
  output$feedback_status_editor <- renderUI({
    sel <- input$feedback_admin_table_rows_selected
    df <- displayedFeedback()
    if (is.null(sel) || length(sel) != 1 || nrow(df) < sel) return(NULL)
    row <- df[sel, , drop = FALSE]

    if (is_feedback_admin()) {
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
    } else {
      # Non-admins: view-only. Label derived from the validated enum (no raw text).
      status_label <- switch(row$Status,
        "resolved"    = "Resolved",
        "in_progress" = "In Progress",
        "wont_fix"    = "Won't Fix",
        "duplicate"   = "Duplicate",
        "Open")
      div(class = "card mt-3 border-secondary",
        div(class = "card-header bg-secondary text-white", icon("eye"), " ",
            tags$code(row$ID), " ", tags$strong(row$Subject)),
        div(class = "card-body",
          tags$p(class = "mb-1", tags$strong("Status: "), status_label),
          tags$small(class = "text-muted", icon("lock"), " Only admins can change status.")
        )
      )
    }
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

  bowtie_log("Feedback module initialized", level = "info")
}
