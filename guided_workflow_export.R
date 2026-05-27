# =============================================================================
# Guided Workflow - Export & Persistence Functions
# Extracted from guided_workflow.R for maintainability
# =============================================================================
# Contains:
#   - init_workflow_export()  - Initializes all export/save/load handlers
#     - Finalization status output
#     - Finalize workflow button handlers (Step 8 + legacy)
#     - Export to Excel handler
#     - PDF report generation handler
#     - Load to Main Application handler
#     - Workflow help modal
#     - Load/save progress handlers (JSON + legacy RDS)
#     - Download handler (JSON format)
# =============================================================================


#' Initialize export and persistence handlers for the guided workflow
#'
#' Sets up all observers and download handlers related to workflow finalization,
#' export (Excel, PDF), loading to main app, and save/load progress.
#' Must be called inside moduleServer() with local = TRUE.
#'
#' @param input Shiny input object
#' @param output Shiny output object
#' @param session Shiny session object
#' @param workflow_state reactiveVal holding the workflow state
#' @param workflow_complete_reactive narrowed reactive for completion status
#' @param lang reactive returning current language code
#' @param selected_activities reactiveVal for activities list
#' @param selected_pressures reactiveVal for pressures list
#' @param selected_preventive_controls reactiveVal for preventive controls list
#' @param selected_consequences reactiveVal for consequences list
#' @param selected_protective_controls reactiveVal for protective controls list
#' @param selected_escalation_factors reactiveVal for escalation factors list
#' @param reviewed_selections Optional reactive returning reviewed/filtered selections from Step 8 Review
init_workflow_export <- function(input, output, session, workflow_state,
                                 workflow_complete_reactive, lang,
                                 selected_activities, selected_pressures,
                                 selected_preventive_controls, selected_consequences,
                                 selected_protective_controls, selected_escalation_factors,
                                 reviewed_selections = NULL) {

  # =============================================================================
  # FINALIZATION & EXPORT
  # =============================================================================

  # Finalization status output
  # Uses narrowed workflow_complete_reactive to only re-render when completion changes
  output$finalization_status <- renderUI({
    is_complete <- workflow_complete_reactive()

    if (is_complete) {
      # Read converted data count only when complete (isolate to avoid extra dependency)
      scenario_count <- isolate({
        state <- workflow_state()
        if (!is.null(state$converted_main_data)) nrow(state$converted_main_data) else 0
      })
      div(class = "d-flex align-items-center",
        span(class = "badge bg-success fs-6 me-2",
             tagList(icon("check-circle"), " Finalized")),
        span(class = "text-success",
             paste("Ready to export -", scenario_count, "scenarios"))
      )
    } else {
      span(class = "text-muted fst-italic", "Not yet finalized")
    }
  })

  # Handle workflow finalization from Step 8 button
  observeEvent(input$finalize_workflow_btn, {
    state <- workflow_state()

    # Final validation
    validation_result <- validate_current_step(state, input)
    if (!validation_result$is_valid) {
      notify_error(validation_result$message)
      return()
    }

    # Save final step data
    state <- save_step_data(state, input)

    # Mark final step as complete
    if (!state$total_steps %in% state$completed_steps) {
      state$completed_steps <- c(state$completed_steps, state$total_steps)
    }

    # Update progress to 100%
    state$progress_percentage <- 100

    # Mark workflow as complete
    state$workflow_complete <- TRUE

    # Convert workflow data to main application format
    reviewed <- tryCatch(reviewed_selections(), error = function(e) {
      log_warning(paste("[EXPORT] Could not retrieve reviewed selections:", e$message))
      NULL
    })
    converted_data <- convert_to_main_data_format(state$project_data, reviewed_selections = reviewed)
    if (is.null(converted_data) || nrow(converted_data) == 0) {
      notify_error("Could not convert workflow data — please review your selections and try again.")
      return()
    }
    state$converted_main_data <- converted_data

    log_success(paste("Workflow finalized! Data rows:", nrow(converted_data)))

    workflow_state(state)

    # Clear autosave - workflow is complete, no need to keep autosave
    session$sendCustomMessage("clearAutosave", list())

    notify_success("Workflow finalized successfully! You can now export or view the diagram.",
      duration = NOTIFICATION_DURATION_SUCCESS
    )
  })

  # Handle workflow finalization from navigation button (legacy)
  observeEvent(input$finalize_workflow, {
    state <- workflow_state()

    # Final validation
    validation_result <- validate_current_step(state, input)
    if (!validation_result$is_valid) {
      notify_error(validation_result$message)
      return()
    }

    # Save final step data
    state <- save_step_data(state, input)

    # Mark workflow as complete
    state$workflow_complete <- TRUE

    # Convert workflow data to main application format
    reviewed <- tryCatch(reviewed_selections(), error = function(e) {
      log_warning(paste("[EXPORT] Could not retrieve reviewed selections:", e$message))
      NULL
    })
    converted_data <- convert_to_main_data_format(state$project_data, reviewed_selections = reviewed)
    if (is.null(converted_data) || nrow(converted_data) == 0) {
      notify_error("Could not convert workflow data — please review your selections and try again.")
      return()
    }
    state$converted_main_data <- converted_data

    workflow_state(state)

    # Clear autosave - workflow is complete, no need to keep autosave
    session$sendCustomMessage("clearAutosave", list())

    notify_success("Workflow finalized! You can now export or view the diagram.",
      duration = NOTIFICATION_DURATION_SUCCESS
    )
  })

  # =============================================================================
  # EXPORT HANDLERS FOR STEP 8
  # =============================================================================

  # Handler for Export to Excel
  observeEvent(input$export_excel, {
    state <- workflow_state()

    # Check if workflow is complete
    if (!isTRUE(state$workflow_complete)) {
      notify_warning("Please complete the workflow first by clicking 'Complete Workflow'.", duration = NOTIFICATION_DURATION_WARNING)
      return()
    }

    tryCatch({
      # Get converted data
      converted_data <- state$converted_main_data

      if (is.null(converted_data) || nrow(converted_data) == 0) {
        # Try to convert now
        converted_data <- convert_to_main_data_format(state$project_data)
        state$converted_main_data <- converted_data
        workflow_state(state)
      }

      # Create filename with timestamp and session ID to prevent race conditions
      project_name <- state$project_data$project_name %||% "Bowtie"
      project_name <- gsub("[^A-Za-z0-9_-]", "_", project_name)  # Sanitize filename
      # Include session token to ensure unique filenames across concurrent users
      session_id <- if (!is.null(session$token)) substr(session$token, 1, 8) else format(Sys.time(), "%H%M%S")
      filename <- paste0(project_name, "_", format(Sys.Date(), "%Y%m%d"), "_", session_id, ".xlsx")

      # Create temporary file using session-specific path to avoid race conditions
      temp_file <- session_temp_file(session, prefix = paste0("export_", project_name), fileext = ".xlsx")

      # Export using the existing function from vocabulary_bowtie_generator.R
      # Note: This function should be sourced in global.R
      if (exists("export_bowtie_to_excel")) {
        export_bowtie_to_excel(converted_data, temp_file)

        # Trigger download
        notify_success(paste("\u2705 Excel file created:", filename), duration = NOTIFICATION_DURATION_SUCCESS)

        # Return file info for download handler (if downloadHandler is implemented)
        # For now, just notify where the file is saved
        notify_info(paste("File saved to:", temp_file), duration = NOTIFICATION_DURATION_LONG)
      } else {
        # Fallback: use openxlsx directly (already loaded by global.R)
        wb <- openxlsx::createWorkbook()
        addWorksheet(wb, "Bowtie_Data")
        text_cols <- names(converted_data)[sapply(converted_data, is.character)]
        for (col in text_cols) {
          converted_data[[col]] <- sanitize_excel_text(converted_data[[col]])
        }
        writeData(wb, "Bowtie_Data", converted_data)

        # Add summary sheet
        addWorksheet(wb, "Summary")
        summary_data <- data.frame(
          Metric = c("Project Name", "Central Problem", "Total Entries",
                     "Unique Activities", "Unique Consequences", "Export Date"),
          Value = c(
            state$project_data$project_name %||% "Unnamed",
            state$project_data$problem_statement %||% "Unnamed",
            nrow(converted_data),
            length(unique(converted_data$Activity)),
            length(unique(converted_data$Consequence)),
            as.character(Sys.time())
          ),
          stringsAsFactors = FALSE
        )
        if ("Value" %in% names(summary_data)) {
          summary_data$Value <- sanitize_excel_text(summary_data$Value)
        }
        writeData(wb, "Summary", summary_data)

        # Add references sheet if knowledge base is available
        if (exists("CAUSAL_KB") && exists("get_kb_references")) {
          refs <- get_kb_references()
          ref_sheet <- data.frame(
            Citation = refs$formatted,
            URL = refs$url,
            stringsAsFactors = FALSE
          )
          addWorksheet(wb, "References")
          writeData(wb, "References", ref_sheet)
        }

        # Add Connection Risk Assessment sheet if available
        conn_props <- tryCatch({
          rs <- reviewed_selections()
          if (!is.null(rs$connection_properties)) {
            cp <- rs$connection_properties
            cp$status <- "approved"
            # Sanitize all text columns against Excel formula injection
            for (col in c("from", "to", "notes")) {
              if (col %in% names(cp)) {
                cp[[col]] <- sanitize_excel_text(cp[[col]])
              }
            }
            cp
          } else NULL
        }, error = function(e) {
          log_warning(paste("[EXPORT] Connection Risk Assessment sheet skipped:", e$message))
          NULL
        })
        if (!is.null(conn_props) && is.data.frame(conn_props) && nrow(conn_props) > 0) {
          addWorksheet(wb, "Connection Risk Assessment")
          writeData(wb, "Connection Risk Assessment", conn_props)
        }

        # Save workbook
        saveWorkbook(wb, temp_file, overwrite = TRUE)

        notify_success(paste("\u2705 Excel file exported:", filename), duration = NOTIFICATION_DURATION_SUCCESS)
      }

    }, error = function(e) {
      notify_error(paste("\u274c Export failed:", e$message), duration = NOTIFICATION_DURATION_ERROR)
    })
  })

  # Handler for Generate PDF Report
  observeEvent(input$export_pdf, {
    state <- workflow_state()

    # Check if workflow is complete
    if (!isTRUE(state$workflow_complete)) {
      notify_warning("Please complete the workflow first by clicking 'Complete Workflow'.", duration = NOTIFICATION_DURATION_WARNING)
      return()
    }

    tryCatch({
      # Create a simple PDF report using base graphics or ggplot2
      project_name <- state$project_data$project_name %||% "Bowtie_Report"
      project_name <- gsub("[^A-Za-z0-9_-]", "_", project_name)
      # Include session token to ensure unique filenames across concurrent users
      session_id <- if (!is.null(session$token)) substr(session$token, 1, 8) else format(Sys.time(), "%H%M%S")
      filename <- paste0(project_name, "_Report_", format(Sys.Date(), "%Y%m%d"), "_", session_id, ".pdf")
      # Use session-specific temp file to avoid race conditions between users
      temp_file <- session_temp_file(session, prefix = paste0("report_", project_name), fileext = ".pdf")

      # Create PDF with summary information
      pdf(temp_file, width = 11, height = 8.5)
      on.exit(dev.off(), add = TRUE)

      # Title page
      plot.new()
      text(0.5, 0.9, "Bowtie Risk Assessment Report", cex = 2.5, font = 2)
      text(0.5, 0.8, state$project_data$project_name %||% "Unnamed Project", cex = 2)
      text(0.5, 0.7, paste("Generated:", format(Sys.time(), "%Y-%m-%d %H:%M")), cex = 1.2)

      # Summary statistics page
      plot.new()
      text(0.5, 0.95, "Assessment Summary", cex = 2, font = 2)

      y_pos <- 0.85
      line_height <- 0.06

      # Project info
      text(0.1, y_pos, "Central Problem:", pos = 4, cex = 1.3, font = 2)
      text(0.1, y_pos - line_height, state$project_data$problem_statement %||% "Not specified",
           pos = 4, cex = 1.1)
      y_pos <- y_pos - 3 * line_height

      # Activities
      if (y_pos < 0.05) { plot.new(); y_pos <- 0.95 }
      activities <- state$project_data$activities %||% list()
      text(0.1, y_pos, paste("Human Activities (", length(activities), "):"),
           pos = 4, cex = 1.3, font = 2)
      if (length(activities) > 0) {
        for(i in seq_along(activities)[1:min(10, length(activities))]) {
          text(0.15, y_pos - i * line_height, paste("-", activities[i]), pos = 4, cex = 1)
        }
        y_pos <- y_pos - (min(10, length(activities)) + 1.5) * line_height
      } else {
        y_pos <- y_pos - line_height
      }

      # Pressures
      if (y_pos < 0.05) { plot.new(); y_pos <- 0.95 }
      pressures <- state$project_data$pressures %||% list()
      text(0.1, y_pos, paste("Environmental Pressures (", length(pressures), "):"),
           pos = 4, cex = 1.3, font = 2)
      if (length(pressures) > 0) {
        for(i in seq_along(pressures)[1:min(8, length(pressures))]) {
          text(0.15, y_pos - i * line_height, paste("-", pressures[i]), pos = 4, cex = 1)
        }
        y_pos <- y_pos - (min(8, length(pressures)) + 1.5) * line_height
      }

      # Page 3: Controls and Consequences
      plot.new()
      text(0.5, 0.95, "Controls & Consequences", cex = 2, font = 2)

      y_pos <- 0.85

      # Preventive Controls
      prev_controls <- state$project_data$preventive_controls %||% list()
      text(0.1, y_pos, paste("Preventive Controls (", length(prev_controls), "):"),
           pos = 4, cex = 1.3, font = 2)
      if (length(prev_controls) > 0) {
        for(i in seq_along(prev_controls)[1:min(8, length(prev_controls))]) {
          text(0.15, y_pos - i * line_height, paste("-", prev_controls[i]), pos = 4, cex = 1)
        }
        y_pos <- y_pos - (min(8, length(prev_controls)) + 1.5) * line_height
      } else {
        y_pos <- y_pos - line_height
      }

      # Consequences
      if (y_pos < 0.05) { plot.new(); y_pos <- 0.95 }
      consequences <- state$project_data$consequences %||% list()
      text(0.1, y_pos, paste("Consequences (", length(consequences), "):"),
           pos = 4, cex = 1.3, font = 2)
      if (length(consequences) > 0) {
        for(i in seq_along(consequences)[1:min(8, length(consequences))]) {
          text(0.15, y_pos - i * line_height, paste("-", consequences[i]), pos = 4, cex = 1)
        }
      }

      # Protective Controls
      if (y_pos < 0.05) { plot.new(); y_pos <- 0.95 }
      prot_controls <- state$project_data$protective_controls %||% list()
      if (length(prot_controls) > 0) {
        y_pos <- y_pos - (min(8, length(consequences)) + 2) * line_height
        text(0.1, y_pos, paste("Protective Controls (", length(prot_controls), "):"),
             pos = 4, cex = 1.3, font = 2)
        for(i in seq_along(prot_controls)[1:min(6, length(prot_controls))]) {
          text(0.15, y_pos - i * line_height, paste("-", prot_controls[i]), pos = 4, cex = 1)
        }
      }

      notify_success(paste("\u2705 PDF report generated:", filename), duration = NOTIFICATION_DURATION_SUCCESS)

      notify_info(paste("File saved to:", temp_file), duration = NOTIFICATION_DURATION_LONG)

    }, error = function(e) {
      notify_error(paste("\u274c PDF generation failed:", e$message), duration = NOTIFICATION_DURATION_ERROR)
    })
  })

  # Handler for Load to Main Application (View Bowtie Diagram)
  observeEvent(input$load_to_main, {
    state <- workflow_state()

    # Check if workflow is complete
    if (!isTRUE(state$workflow_complete)) {
      notify_warning("Please finalize the workflow first by clicking 'Finalize Workflow'.", duration = NOTIFICATION_DURATION_WARNING)
      return()
    }

    tryCatch({
      # Always regenerate converted data to ensure fresh state trigger
      log_info("Preparing bowtie data for main application...")
      reviewed <- tryCatch(reviewed_selections(), error = function(e) {
        log_warning(paste("[EXPORT] Could not retrieve reviewed selections:", e$message))
        NULL
      })
      converted_data <- convert_to_main_data_format(state$project_data, reviewed_selections = reviewed)

      # Validate data
      if (is.null(converted_data) || !is.data.frame(converted_data) || nrow(converted_data) == 0) {
        notify_error("No data available to load. Please ensure your workflow has data.", duration = NOTIFICATION_DURATION_ERROR)
        return()
      }

      log_info(paste("Generated", nrow(converted_data), "bowtie scenarios"))
      log_debug(paste("Columns:", paste(names(converted_data), collapse = ", ")))

      # Success notification
      notify_info(paste("Loading", nrow(converted_data), "scenarios..."), duration = NOTIFICATION_DURATION_INFO)

      # Update state with fresh data and trigger timestamp to force reactive update
      state$converted_main_data <- converted_data
      state$data_load_timestamp <- Sys.time()
      state$navigate_to_bowtie <- TRUE
      workflow_state(state)

      log_success("State updated with converted data")

      # Small delay to allow reactive to propagate, then navigate
      shinyjs::delay(500, {
        shinyjs::runjs("
          // Try multiple selectors for bs4Dash compatibility
          var bowtieLink = $('a[href=\"#shiny-tab-bowtie\"]');
          if (bowtieLink.length > 0) {
            bowtieLink.click();
          } else {
            bowtieLink = $('a[data-value=\"bowtie\"]');
            if (bowtieLink.length > 0) {
              bowtieLink.click();
            }
          }
          // Also ensure tab content is shown
          $('#shiny-tab-bowtie').addClass('active show');
          $('.tab-pane').not('#shiny-tab-bowtie').removeClass('active show');
        ")
      })

      # Show success message
      notify_info("Opening Bowtie Diagram...", duration = NOTIFICATION_DURATION_SUCCESS)

    }, error = function(e) {
      notify_error(paste("Failed to load data:", e$message), duration = NOTIFICATION_DURATION_ERROR)
    })
  })

  # =============================================================================
  # SAVE & LOAD FUNCTIONALITY
  # =============================================================================

  # Workflow help button - show help modal
  observeEvent(input$workflow_help, {
    showModal(modalDialog(
      title = tagList(icon("question-circle"), " Guided Workflow Help"),
      size = "l",
      easyClose = TRUE,
      tagList(
        h4("How to use the Guided Workflow"),
        tags$ol(
          tags$li(strong("Project Setup"), " - Enter basic project information and select an environmental scenario template"),
          tags$li(strong("Central Problem"), " - Define the core environmental problem to analyze"),
          tags$li(strong("Threats & Causes"), " - Select activities and pressures from the vocabulary"),
          tags$li(strong("Preventive Controls"), " - Choose mitigation measures"),
          tags$li(strong("Consequences"), " - Identify potential environmental impacts"),
          tags$li(strong("Protective Controls"), " - Add protective measures and recovery controls"),
          tags$li(strong("Escalation Factors"), " - Define threats to control effectiveness"),
          tags$li(strong("Review & Adjust"), " - Review selections, toggle connections, exclude items"),
          tags$li(strong("Finalize & Export"), " - Export your completed bowtie analysis")
        ),
        hr(),
        p(icon("lightbulb"), " Tip: Use the Save/Load buttons to preserve your progress between sessions.")
      ),
      footer = modalButton("Close")
    ))
  })

  # Trigger hidden file input for loading
  observeEvent(input$workflow_load_btn, {
    # Check if user has selected local folder storage mode
    storage_mode <- input$storage_mode
    local_path <- input$local_folder_path

    if (!is.null(storage_mode) && storage_mode == "local" &&
        !is.null(local_path) && nchar(local_path) > 0 && dir.exists(local_path)) {
      # Show modal to select from local files
      files <- list.files(local_path, pattern = "_workflow_.*\\.rds$", full.names = FALSE)

      if (length(files) == 0) {
        notify_warning("No workflow files found in local folder")
        # Fall back to file picker
        shinyjs::runjs("$('#guided_workflow-workflow_load_file_hidden').click();")
      } else {
        ns <- session$ns
        # Show file selection modal
        showModal(modalDialog(
          title = tagList(icon("folder-open"), " Load Workflow from Local Folder"),
          selectInput(ns("local_workflow_file"),
                      "Select workflow file:",
                      choices = files,
                      selected = files[1]),
          footer = tagList(
            modalButton("Cancel"),
            actionButton(ns("load_local_workflow_confirm"),
                        "Load",
                        class = "btn-primary",
                        icon = icon("upload"))
          ),
          easyClose = TRUE
        ))
      }
    } else {
      # Use standard file picker
      shinyjs::runjs("$('#guided_workflow-workflow_load_file_hidden').click();")
    }
  })

  # Handle loading from local folder selection
  observeEvent(input$load_local_workflow_confirm, {
    local_path <- input$local_folder_path
    selected_file <- input$local_workflow_file

    if (!is.null(local_path) && !is.null(selected_file)) {
      filepath <- file.path(local_path, selected_file)

      tryCatch({
        # SECURITY: Use safe_readRDS to validate file before deserialization
        loaded_state <- safe_readRDS(filepath, expected_class = "list")
        removeModal()

        # Basic validation and load (same as regular file load)
        if (is.list(loaded_state) && "current_step" %in% names(loaded_state)) {
          workflow_state(loaded_state)
          notify_success(paste("\u2705 Loaded workflow from local folder:", selected_file))
        } else {
          notify_error("\u274c Invalid workflow file.")
        }

      }, error = function(e) {
        removeModal()
        notify_error(paste("\u274c Failed to load:", e$message))
      })
    }
  })

  # Handle file loading from file picker (supports JSON and legacy RDS)
  observeEvent(input$workflow_load_file_hidden, {
    file <- input$workflow_load_file_hidden
    req(file)

    tryCatch({
      # Detect file format and load accordingly
      if (grepl("\\.json$", file$name, ignore.case = TRUE)) {
        # Load JSON format (new default) with size validation
        json_content <- readLines(file$datapath, warn = FALSE)
        json_text <- paste(json_content, collapse = "\n")
        loaded_state <- safe_fromJSON(json_text)  # SECURITY: Use safe JSON parser
      } else {
        # Load RDS format (legacy support) with security validation
        loaded_state <- safe_readRDS(file$datapath, expected_class = "list")  # SECURITY
      }

      # Basic validation of loaded state
      if (is.list(loaded_state) && "current_step" %in% names(loaded_state)) {

        # Migrate old data structures if needed
        if (!is.null(loaded_state$project_data)) {
          # Ensure activities and pressures are character vectors, not data frames
          if (!is.null(loaded_state$project_data$activities)) {
            if (is.data.frame(loaded_state$project_data$activities)) {
              # Extract from old data frame format
              if ("Activity" %in% names(loaded_state$project_data$activities)) {
                loaded_state$project_data$activities <- loaded_state$project_data$activities$Activity
              } else if ("Actvity" %in% names(loaded_state$project_data$activities)) {
                # Fix old typo
                loaded_state$project_data$activities <- loaded_state$project_data$activities$Actvity
              }
            }
            # Convert to character vector
            loaded_state$project_data$activities <- as.character(loaded_state$project_data$activities)
          }

          if (!is.null(loaded_state$project_data$pressures)) {
            if (is.data.frame(loaded_state$project_data$pressures)) {
              # Extract from old data frame format
              if ("Pressure" %in% names(loaded_state$project_data$pressures)) {
                loaded_state$project_data$pressures <- loaded_state$project_data$pressures$Pressure
              }
            }
            # Convert to character vector
            loaded_state$project_data$pressures <- as.character(loaded_state$project_data$pressures)
          }

          # Ensure preventive controls are character vectors
          if (!is.null(loaded_state$project_data$preventive_controls)) {
            if (is.data.frame(loaded_state$project_data$preventive_controls)) {
              # Extract from old data frame format
              if ("Control" %in% names(loaded_state$project_data$preventive_controls)) {
                loaded_state$project_data$preventive_controls <- loaded_state$project_data$preventive_controls$Control
              }
            }
            # Convert to character vector
            loaded_state$project_data$preventive_controls <- as.character(loaded_state$project_data$preventive_controls)
          }

          # Ensure consequences are character vectors
          if (!is.null(loaded_state$project_data$consequences)) {
            if (is.data.frame(loaded_state$project_data$consequences)) {
              # Extract from old data frame format
              if ("Consequence" %in% names(loaded_state$project_data$consequences)) {
                loaded_state$project_data$consequences <- loaded_state$project_data$consequences$Consequence
              }
            }
            # Convert to character vector
            loaded_state$project_data$consequences <- as.character(loaded_state$project_data$consequences)
          }

          # Ensure protective controls are character vectors
          if (!is.null(loaded_state$project_data$protective_controls)) {
            if (is.data.frame(loaded_state$project_data$protective_controls)) {
              # Extract from old data frame format
              if ("Control" %in% names(loaded_state$project_data$protective_controls)) {
                loaded_state$project_data$protective_controls <- loaded_state$project_data$protective_controls$Control
              }
            }
            # Convert to character vector
            loaded_state$project_data$protective_controls <- as.character(loaded_state$project_data$protective_controls)
          }

          # Ensure escalation factors are character vectors
          if (!is.null(loaded_state$project_data$escalation_factors)) {
            if (is.data.frame(loaded_state$project_data$escalation_factors)) {
              # Extract from old data frame format
              if ("Escalation Factor" %in% names(loaded_state$project_data$escalation_factors)) {
                loaded_state$project_data$escalation_factors <- loaded_state$project_data$escalation_factors$`Escalation Factor`
              } else if ("escalation_factor" %in% names(loaded_state$project_data$escalation_factors)) {
                loaded_state$project_data$escalation_factors <- loaded_state$project_data$escalation_factors$escalation_factor
              }
            }
            # Convert to character vector
            loaded_state$project_data$escalation_factors <- as.character(loaded_state$project_data$escalation_factors)
          }
        }

        # Migrate 8-step saved files to 9-step format
        if (is.null(loaded_state$total_steps) || loaded_state$total_steps < 9) {
          loaded_state$total_steps <- 9
          # Remap old step 8 (finalize) to new step 9
          if (!is.null(loaded_state$current_step) && loaded_state$current_step == 8) {
            loaded_state$current_step <- 9
          }
          # Update completed_steps: 8 -> 9
          if (8 %in% loaded_state$completed_steps) {
            loaded_state$completed_steps <- c(
              setdiff(loaded_state$completed_steps, 8), 9
            )
          }
          # Initialize empty exclusion fields
          if (is.null(loaded_state$project_data$excluded_activities)) {
            loaded_state$project_data$excluded_activities <- character(0)
            loaded_state$project_data$excluded_pressures <- character(0)
            loaded_state$project_data$excluded_preventive <- character(0)
            loaded_state$project_data$excluded_consequences <- character(0)
            loaded_state$project_data$excluded_protective <- character(0)
            loaded_state$project_data$disabled_connections <- data.frame(
              from = character(0), to = character(0), type = character(0),
              stringsAsFactors = FALSE
            )
          }
          bowtie_log("Migrated saved workflow from 8-step to 9-step format", level = "info")
        }

        workflow_state(loaded_state)

        # Update the reactive values based on current step
        if (loaded_state$current_step == 3) {
          if (!is.null(loaded_state$project_data$activities)) {
            selected_activities(loaded_state$project_data$activities)
          }
          if (!is.null(loaded_state$project_data$pressures)) {
            selected_pressures(loaded_state$project_data$pressures)
          }
        } else if (loaded_state$current_step == 4) {
          if (!is.null(loaded_state$project_data$activities)) {
            selected_activities(loaded_state$project_data$activities)
          }
          if (!is.null(loaded_state$project_data$pressures)) {
            selected_pressures(loaded_state$project_data$pressures)
          }
          if (!is.null(loaded_state$project_data$preventive_controls)) {
            selected_preventive_controls(loaded_state$project_data$preventive_controls)
          }
        } else if (loaded_state$current_step == 5) {
          if (!is.null(loaded_state$project_data$consequences)) {
            selected_consequences(loaded_state$project_data$consequences)
          }
        } else if (loaded_state$current_step == 6) {
          if (!is.null(loaded_state$project_data$consequences)) {
            selected_consequences(loaded_state$project_data$consequences)
          }
          if (!is.null(loaded_state$project_data$protective_controls)) {
            selected_protective_controls(loaded_state$project_data$protective_controls)
          }
        } else if (loaded_state$current_step == 7) {
          if (!is.null(loaded_state$project_data$escalation_factors)) {
            selected_escalation_factors(loaded_state$project_data$escalation_factors)
          }
        } else if (loaded_state$current_step >= 8) {
          # Restore all reactive values for review/finalize steps
          if (!is.null(loaded_state$project_data$activities)) {
            selected_activities(loaded_state$project_data$activities)
          }
          if (!is.null(loaded_state$project_data$pressures)) {
            selected_pressures(loaded_state$project_data$pressures)
          }
          if (!is.null(loaded_state$project_data$preventive_controls)) {
            selected_preventive_controls(loaded_state$project_data$preventive_controls)
          }
          if (!is.null(loaded_state$project_data$consequences)) {
            selected_consequences(loaded_state$project_data$consequences)
          }
          if (!is.null(loaded_state$project_data$protective_controls)) {
            selected_protective_controls(loaded_state$project_data$protective_controls)
          }
          if (!is.null(loaded_state$project_data$escalation_factors)) {
            selected_escalation_factors(loaded_state$project_data$escalation_factors)
          }
        }

        notify_success("\u2705 Workflow progress loaded successfully!")
      } else {
        notify_error("\u274c Invalid workflow file.")
      }
    }, error = function(e) {
      notify_error(paste(t("gw_error_loading", lang()), e$message))
    })
  })

  # Handle file download (saving) - Uses JSON format for browser compatibility
  output$workflow_download <- downloadHandler(
    filename = function() {
      project_name <- workflow_state()$project_data$project_name %||% "untitled"
      # Use .json extension - browsers recognize this as safe
      paste0(gsub(" ", "_", project_name), "_bowtie_", Sys.Date(), ".json")
    },
    content = function(file) {
      tryCatch({
        state_to_save <- workflow_state()
        state_to_save$last_saved <- format(Sys.time(), "%Y-%m-%d %H:%M:%S")
        state_to_save$app_version <- APP_CONFIG$VERSION %||% "5.4.0"
        state_to_save$file_format <- "bowtie_workflow_v1"

        # Convert to JSON for browser-safe download
        json_content <- jsonlite::toJSON(state_to_save, auto_unbox = TRUE, pretty = TRUE)
        writeLines(json_content, file)

        # Check if local storage mode is selected - save backup copy
        storage_mode <- input$storage_mode
        local_path <- input$local_folder_path

        # Additionally save to local folder if that mode is selected
        if (!is.null(storage_mode) && storage_mode == "local" &&
            !is.null(local_path) && nchar(local_path) > 0 && dir.exists(local_path)) {
          tryCatch({
            project_name <- state_to_save$project_data$project_name %||% "untitled"
            local_filename <- paste0(gsub(" ", "_", project_name), "_bowtie_", Sys.Date(), ".json")
            local_filepath <- file.path(local_path, local_filename)
            writeLines(json_content, local_filepath)

            notify_info(paste("Also saved to local folder:", local_filename), duration = NOTIFICATION_DURATION_SUCCESS)
          }, error = function(e) {
            notify_warning(paste("Could not save to local folder:", e$message))
          })
        }

        notify_success("Workflow saved successfully!", duration = NOTIFICATION_DURATION_SUCCESS)
      }, error = function(e) {
        log_error(paste("[EXPORT] Workflow save failed:", e$message))
        writeLines(jsonlite::toJSON(list(
          error = TRUE,
          message = paste("Save failed:", e$message),
          timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S")
        ), auto_unbox = TRUE, pretty = TRUE), file)
      })
    },
    contentType = "application/json"  # JSON MIME type - browsers trust this
  )
}
