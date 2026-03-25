# =============================================================================
# guided_workflow_connection_review.R
# Card-based Connection Review Module (SES-style)
# =============================================================================

CONN_REVIEW_BATCHES <- list(
  list(key = "activity_pressure", label = "Activity \u2192 Pressure", icon = "arrow-right"),
  list(key = "control_pressure", label = "Control \u2192 Pressure", icon = "shield-halved"),
  list(key = "consequence_protective", label = "Consequence \u2192 Protective", icon = "life-ring")
)

CARDS_PER_PAGE <- 20

make_connection_key <- function(from, to, type) {
  paste(from, to, type, sep = "|")
}

safe_dom_id <- function(key) {
  gsub("[^a-zA-Z0-9]", "_", key)
}

js_escape_string <- function(s) {
  if (is.null(s) || length(s) == 0) return("")
  s <- as.character(s)
  if (is.na(s)) return("")
  s <- gsub("\\\\", "\\\\\\\\", s)
  s <- gsub("'", "\\\\'", s)
  s <- gsub('"', '\\\\"', s)
  s <- gsub("\n", "\\\\n", s, fixed = TRUE)
  s <- gsub("\r", "\\\\r", s, fixed = TRUE)
  s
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
           else if (pct > 0) "info"
           else "secondary"
  list(total = total, approved = n_approved, rejected = n_rejected,
       pending = n_pending, pct = pct, color = color)
}

build_connection_card <- function(conn_row, key, ns, status = "pending",
                                  amended = NULL, element_warning = FALSE) {
  safe_key <- safe_dom_id(key)
  js_key <- js_escape_string(key)
  card_class <- paste("conn-card", paste0("conn-", status))
  card_id <- ns(paste0("card_", safe_key))

  lik_val <- amended$likelihood %||% 3L
  sev_val <- amended$severity %||% 3L
  conf_val <- amended$confidence %||% 3L
  notes_val <- amended$notes %||% ""

  # Use raw HTML inputs (not sliderInput/textInput) to avoid duplicate ID warnings on re-render
  lik_id <- paste0("lik_", safe_key)
  sev_id <- paste0("sev_", safe_key)
  conf_id <- paste0("conf_", safe_key)
  notes_id <- paste0("notes_", safe_key)

  # JS to read slider values and send with approve
  approve_js <- sprintf(
    "var c=document.getElementById('%s'); var lik=c.querySelector('[data-field=\"lik\"]').value; var sev=c.querySelector('[data-field=\"sev\"]').value; var conf=c.querySelector('[data-field=\"conf\"]').value; var notes=c.querySelector('[data-field=\"notes\"]').value; Shiny.setInputValue('%sapprove_card', {key:'%s', lik:+lik, sev:+sev, conf:+conf, notes:notes, nonce:Math.random()})",
    card_id, ns(""), js_key)
  reject_js <- sprintf(
    "Shiny.setInputValue('%sreject_card', {key:'%s', nonce:Math.random()})",
    ns(""), js_key)

  tags$div(id = card_id, class = card_class,
    tags$div(class = "card-header-text",
      htmltools::HTML(htmltools::htmlEscape(as.character(conn_row$from))), " \u2192 ",
      htmltools::HTML(htmltools::htmlEscape(as.character(conn_row$to)))
    ),
    if (element_warning) tags$span(class = "badge bg-warning ms-2", "Element excluded"),
    tags$div(class = "slider-row",
      tags$label(paste0("Likelihood: ", lik_val), id = paste0(card_id, "_lik_label")),
      tags$input(type = "range", min = "1", max = "5", value = as.character(lik_val), step = "1",
                 `data-field` = "lik", style = "width:100%;",
                 oninput = sprintf("document.getElementById('%s_lik_label').textContent='Likelihood: '+this.value", card_id))
    ),
    tags$div(class = "slider-row",
      tags$label(paste0("Severity: ", sev_val), id = paste0(card_id, "_sev_label")),
      tags$input(type = "range", min = "1", max = "5", value = as.character(sev_val), step = "1",
                 `data-field` = "sev", style = "width:100%;",
                 oninput = sprintf("document.getElementById('%s_sev_label').textContent='Severity: '+this.value", card_id))
    ),
    tags$div(class = "slider-row",
      tags$label(paste0("Confidence: ", conf_val), id = paste0(card_id, "_conf_label")),
      tags$input(type = "range", min = "1", max = "5", value = as.character(conf_val), step = "1",
                 `data-field` = "conf", style = "width:100%;",
                 oninput = sprintf("document.getElementById('%s_conf_label').textContent='Confidence: '+this.value", card_id))
    ),
    tags$div(class = "mb-2",
      tags$input(type = "text", `data-field` = "notes", value = notes_val,
                 placeholder = "Optional notes (max 500 chars)", maxlength = "500",
                 class = "form-control form-control-sm", style = "width:100%;")
    ),
    tags$div(class = "d-flex gap-2 mt-2",
      tags$button(class = if (status == "approved") "btn btn-success btn-sm" else "btn btn-outline-success btn-sm",
        onclick = approve_js,
        icon("check"), " Approve"),
      tags$button(class = if (status == "rejected") "btn btn-danger btn-sm" else "btn btn-outline-danger btn-sm",
        onclick = reject_js,
        icon("times"), " Reject")
    )
  )
}

connection_review_ui <- function(id) {
  ns <- NS(id)
  tagList(
    uiOutput(ns("review_progress_dashboard")),
    uiOutput(ns("review_batch_tabs"))
  )
}

connection_review_server <- function(id, connections_reactive, element_selections_reactive) {
  moduleServer(id, function(input, output, session) {
    ns <- session$ns

    review_state <- reactiveValues(
      approved = character(0),
      rejected = character(0),
      amended_data = list(),
      current_page = list()
    )

    conn_keys <- reactive({
      conn <- connections_reactive()
      if (is.null(conn) || nrow(conn) == 0) return(character(0))
      mapply(make_connection_key, conn$from, conn$to, conn$type, USE.NAMES = FALSE)
    })

    # Seed rejected from enabled=FALSE connections — idempotent, safe for back-navigation
    observe({
      conn <- connections_reactive()
      if (is.null(conn) || nrow(conn) == 0) return()
      keys <- mapply(make_connection_key, conn$from, conn$to, conn$type, USE.NAMES = FALSE)
      disabled_keys <- keys[!conn$enabled]
      already_decided <- c(isolate(review_state$approved), isolate(review_state$rejected))
      new_disabled <- setdiff(disabled_keys, already_decided)
      if (length(new_disabled) > 0) {
        review_state$rejected <- union(isolate(review_state$rejected), new_disabled)
      }
    })

    # Pruning observer — removes stale keys when connection set changes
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

    batched <- reactive({
      categorize_bowtie_connections(connections_reactive())
    })

    # Progress dashboard
    output$review_progress_dashboard <- renderUI({
      keys <- conn_keys()
      total <- length(keys)
      n_approved <- sum(keys %in% review_state$approved)
      n_rejected <- sum(keys %in% review_state$rejected)
      n_pending <- total - n_approved - n_rejected
      pct <- if (total > 0) round(n_approved / total * 100) else 0

      tagList(
        fluidRow(
          column(3, div(class = "text-center p-2 border rounded",
            h4(total, class = "mb-0"), tags$small("Total"))),
          column(3, div(class = "text-center p-2 border rounded",
            h4(n_approved, class = "mb-0 text-success"), tags$small("Approved"))),
          column(3, div(class = "text-center p-2 border rounded",
            h4(n_rejected, class = "mb-0 text-danger"), tags$small("Rejected"))),
          column(3, div(class = "text-center p-2 border rounded",
            h4(n_pending, class = "mb-0 text-muted"), tags$small("Pending")))
        ),
        div(class = "progress mt-2 mb-3", style = "height: 8px;",
          div(class = "progress-bar bg-success", role = "progressbar",
              style = paste0("width: ", pct, "%"))
        ),
        actionButton(ns("approve_all_remaining"), tagList(icon("check-double"), " Approve All Remaining"),
                     class = "btn-outline-success btn-sm mb-3")
      )
    })

    card_css <- tags$style(HTML("
      .conn-card { border: 2px solid #dee2e6; border-radius: 8px; padding: 15px; margin-bottom: 10px; transition: all 0.3s; }
      .conn-card.conn-approved { border-color: #28a745; background: #d4edda; }
      .conn-card.conn-rejected { border-color: #dc3545; background: #f8d7da; opacity: 0.7; }
      .conn-card .card-header-text { font-weight: bold; font-size: 1.1em; margin-bottom: 10px; }
      .conn-card .slider-row { margin: 3px 0; }
    "))

    output$review_batch_tabs <- renderUI({
      conn <- connections_reactive()
      if (is.null(conn) || nrow(conn) == 0) {
        return(tagList(
          card_css,
          div(class = "alert alert-info", "No connections to review. Add elements and connections in previous steps.")
        ))
      }

      batches <- categorize_bowtie_connections(conn)
      elements <- element_selections_reactive()

      tabs <- lapply(CONN_REVIEW_BATCHES, function(batch_def) {
        batch_key <- batch_def$key
        batch_df  <- batches[[batch_key]]
        total_rows <- nrow(batch_df)

        # Build key vector for this batch
        batch_keys <- if (total_rows > 0) {
          mapply(make_connection_key, batch_df$from, batch_df$to,
                 batch_df$type, USE.NAMES = FALSE)
        } else {
          character(0)
        }

        # Progress badge
        prog <- calculate_batch_progress(batch_keys, review_state$approved, review_state$rejected)
        badge_label <- paste0(prog$approved, "/", prog$total)
        badge_tag   <- tags$span(class = paste("badge ms-2", paste0("bg-", prog$color)), badge_label)

        tab_label <- tagList(batch_def$label, badge_tag)

        # Pagination
        current_page <- review_state$current_page[[batch_key]] %||% 1L
        current_page <- max(1L, as.integer(current_page))
        total_pages  <- max(1L, ceiling(total_rows / CARDS_PER_PAGE))
        current_page <- min(current_page, total_pages)

        page_start <- (current_page - 1L) * CARDS_PER_PAGE + 1L
        page_end   <- min(current_page * CARDS_PER_PAGE, total_rows)
        page_rows  <- if (total_rows > 0) seq(page_start, page_end) else integer(0)

        # Build cards for current page
        cards <- lapply(page_rows, function(i) {
          row  <- batch_df[i, , drop = FALSE]
          key  <- batch_keys[i]
          status <- if (key %in% review_state$approved) "approved"
                    else if (key %in% review_state$rejected) "rejected"
                    else "pending"
          amended <- review_state$amended_data[[key]]

          # Element exclusion warning
          elem_warn <- FALSE
          if (batch_key == "activity_pressure") {
            from_ok <- isTRUE(row$from %in% (elements$activities %||% character(0)))
            to_ok   <- isTRUE(row$to   %in% (elements$pressures  %||% character(0)))
            elem_warn <- !from_ok || !to_ok
          } else if (batch_key == "control_pressure") {
            from_ok <- isTRUE(row$from %in% (elements$preventive_controls %||% character(0)))
            to_ok   <- isTRUE(row$to %in% c(elements$activities %||% character(0),
                                              elements$pressures  %||% character(0)))
            elem_warn <- !from_ok || !to_ok
          } else if (batch_key == "consequence_protective") {
            from_ok <- isTRUE(row$from %in% (elements$consequences        %||% character(0)))
            to_ok   <- isTRUE(row$to   %in% (elements$protective_controls %||% character(0)))
            elem_warn <- !from_ok || !to_ok
          }

          build_connection_card(row, key, ns, status = status,
                                amended = amended, element_warning = elem_warn)
        })

        # Approve All / Reject All buttons for the batch
        batch_buttons <- div(class = "d-flex gap-2 mb-3",
          tags$button(
            class = "btn btn-outline-success btn-sm",
            onclick = sprintf(
              "Shiny.setInputValue('%sapprove_all_batch', {batch_key: '%s', nonce: Math.random()})",
              ns(""), batch_key),
            icon("check-double"), " Approve All"
          ),
          tags$button(
            class = "btn btn-outline-danger btn-sm",
            onclick = sprintf(
              "Shiny.setInputValue('%sreject_all_batch', {batch_key: '%s', nonce: Math.random()})",
              ns(""), batch_key),
            icon("times-circle"), " Reject All"
          )
        )

        # Pagination controls (only shown when more than one page)
        pagination_ui <- if (total_pages > 1) {
          prev_btn <- if (current_page <= 1) {
            tags$button(class = "btn btn-sm btn-outline-secondary", disabled = "disabled",
                        icon("chevron-left"), " Previous")
          } else {
            tags$button(
              class = "btn btn-sm btn-outline-primary",
              onclick = sprintf(
                "Shiny.setInputValue('%spage_prev', {batch_key: '%s', nonce: Math.random()})",
                ns(""), batch_key),
              icon("chevron-left"), " Previous"
            )
          }

          next_btn <- if (current_page >= total_pages) {
            tags$button(class = "btn btn-sm btn-outline-secondary", disabled = "disabled",
                        "Next ", icon("chevron-right"))
          } else {
            tags$button(
              class = "btn btn-sm btn-outline-primary",
              onclick = sprintf(
                "Shiny.setInputValue('%spage_next', {batch_key: '%s', nonce: Math.random()})",
                ns(""), batch_key),
              "Next ", icon("chevron-right")
            )
          }

          div(class = "d-flex align-items-center gap-3 mt-3",
            prev_btn,
            tags$span(class = "text-muted small",
                      paste0("Page ", current_page, " of ", total_pages)),
            next_btn
          )
        } else {
          NULL
        }

        tab_content <- tagList(
          batch_buttons,
          if (length(cards) == 0) {
            div(class = "alert alert-secondary",
                paste0("No ", batch_def$label, " connections to review."))
          } else {
            tagList(cards)
          },
          pagination_ui
        )

        tabPanel(tab_label, tab_content)
      })

      tagList(
        card_css,
        do.call(tabsetPanel, c(tabs, list(id = ns("batch_tabset"))))
      )
    })

    # Auto-scroll JS — injected once into the page
    scroll_js_injected <- FALSE
    inject_scroll_js <- function() {
      if (!scroll_js_injected) {
        shinyjs::runjs("
          window._connScrollTo = function(cardId, retries) {
            retries = retries || 0;
            var el = document.getElementById(cardId);
            if (el) { el.scrollIntoView({behavior: 'smooth', block: 'center'}); }
            else if (retries < 3) { setTimeout(function() { window._connScrollTo(cardId, retries + 1); }, 200); }
          };
        ")
        scroll_js_injected <<- TRUE
      }
    }

    scroll_to_next_pending <- function(current_key) {
      all_keys <- isolate(conn_keys())
      conn_data <- isolate(connections_reactive())
      if (is.null(conn_data) || length(all_keys) == 0) return()

      batch_type <- conn_data$type[all_keys == current_key][1]
      if (length(batch_type) == 0 || is.na(batch_type)) return()
      batch_keys <- all_keys[conn_data$type == batch_type]
      pending <- setdiff(batch_keys, c(review_state$approved, review_state$rejected))

      if (length(pending) > 0) {
        next_key <- pending[1]
        next_idx <- which(batch_keys == next_key)
        current_page <- review_state$current_page[[batch_type]] %||% 1
        next_page <- ceiling(next_idx / CARDS_PER_PAGE)
        if (next_page != current_page) {
          review_state$current_page[[batch_type]] <- next_page
        }
        next_id <- ns(paste0("card_", safe_dom_id(next_key)))
        inject_scroll_js()
        shinyjs::runjs(sprintf("setTimeout(function() { window._connScrollTo('%s'); }, 300);", next_id))
      } else {
        showNotification("Batch complete!", type = "message", duration = 2)
      }
    }

    # Single approve handler — receives key + slider values from onclick JS
    observeEvent(input$approve_card, {
      info <- input$approve_card
      req(info$key)
      k <- info$key

      # Read slider values from JS payload (sent by onclick, not from Shiny input bindings)
      lik <- as.integer(info$lik %||% 3L)
      sev <- as.integer(info$sev %||% 3L)
      conf <- as.integer(info$conf %||% 3L)
      notes <- substr(as.character(info$notes %||% ""), 1, 500)

      review_state$amended_data[[k]] <- list(
        likelihood = lik, severity = sev, confidence = conf, notes = notes)
      review_state$approved <- union(review_state$approved, k)
      review_state$rejected <- setdiff(review_state$rejected, k)

      scroll_to_next_pending(k)
    })

    # Single reject handler
    observeEvent(input$reject_card, {
      info <- input$reject_card
      req(info$key)
      k <- info$key
      review_state$rejected <- union(review_state$rejected, k)
      review_state$approved <- setdiff(review_state$approved, k)
      scroll_to_next_pending(k)
    })

    # Batch approve — receives batch key from onclick JS
    observeEvent(input$approve_all_batch, {
      info <- input$approve_all_batch
      req(info$batch_key)
      bk <- info$batch_key
      conn <- connections_reactive()
      keys <- conn_keys()
      batch_keys <- keys[conn$type == bk]
      pending <- setdiff(batch_keys, c(review_state$approved, review_state$rejected))

      elements <- tryCatch(element_selections_reactive(), error = function(e) {
        log_warning(paste("[REVIEW] Cannot read element selections:", e$message))
        NULL
      })
      if (is.null(elements)) {
        showNotification("Cannot verify element exclusions. No connections approved.", type = "warning", duration = 4)
        return()
      }

      approved_count <- 0L
      for (k in pending) {
        # Direct row lookup instead of strsplit key parsing
        idx <- which(keys == k)
        if (length(idx) == 0) next
        row <- conn[idx[1], ]

        # Element exclusion check
        skip <- FALSE
        if (!is.null(elements)) {
          if (bk == "activity_pressure") {
            skip <- !(row$from %in% (elements$activities %||% character(0))) ||
                    !(row$to %in% (elements$pressures %||% character(0)))
          } else if (bk == "control_pressure") {
            skip <- !(row$from %in% (elements$preventive_controls %||% character(0))) ||
                    !(row$to %in% c(elements$activities %||% character(0),
                                     elements$pressures %||% character(0)))
          } else if (bk == "consequence_protective") {
            skip <- !(row$from %in% (elements$consequences %||% character(0))) ||
                    !(row$to %in% (elements$protective_controls %||% character(0)))
          }
        }
        if (skip) next

        review_state$approved <- union(review_state$approved, k)
        approved_count <- approved_count + 1L
        if (is.null(review_state$amended_data[[k]])) {
          review_state$amended_data[[k]] <- list(likelihood = 3L, severity = 3L, confidence = 3L, notes = "")
        }
      }
      skipped <- length(pending) - approved_count
      msg <- paste(approved_count, "connections approved")
      if (skipped > 0) msg <- paste0(msg, " (", skipped, " excluded items skipped)")
      showNotification(msg, type = "message", duration = 3)
    })

    # Batch reject
    observeEvent(input$reject_all_batch, {
      info <- input$reject_all_batch
      req(info$batch_key)
      bk <- info$batch_key
      conn <- connections_reactive()
      keys <- conn_keys()
      batch_keys <- keys[conn$type == bk]
      review_state$rejected <- union(review_state$rejected, batch_keys)
      review_state$approved <- setdiff(review_state$approved, batch_keys)
      showNotification("Batch rejected", type = "message", duration = 2)
    })

    observeEvent(input$approve_all_remaining, {
      conn <- connections_reactive()
      keys <- conn_keys()
      pending <- setdiff(keys, c(review_state$approved, review_state$rejected))

      elements <- tryCatch(element_selections_reactive(), error = function(e) {
        log_warning(paste("[REVIEW] Cannot read element selections:", e$message))
        NULL
      })
      if (is.null(elements)) {
        showNotification("Cannot verify element exclusions. No connections approved.", type = "warning", duration = 4)
        return()
      }

      approved_count <- 0L
      for (k in pending) {
        # Direct row lookup instead of strsplit key parsing
        idx <- which(keys == k)
        if (length(idx) == 0) next
        row <- conn[idx[1], ]
        bk <- row$type

        # Element exclusion check
        skip <- FALSE
        if (!is.null(elements)) {
          if (bk == "activity_pressure") {
            skip <- !(row$from %in% (elements$activities %||% character(0))) ||
                    !(row$to %in% (elements$pressures %||% character(0)))
          } else if (bk == "control_pressure") {
            skip <- !(row$from %in% (elements$preventive_controls %||% character(0))) ||
                    !(row$to %in% c(elements$activities %||% character(0),
                                     elements$pressures %||% character(0)))
          } else if (bk == "consequence_protective") {
            skip <- !(row$from %in% (elements$consequences %||% character(0))) ||
                    !(row$to %in% (elements$protective_controls %||% character(0)))
          }
        }
        if (skip) next

        review_state$approved <- union(review_state$approved, k)
        approved_count <- approved_count + 1L
        if (is.null(review_state$amended_data[[k]])) {
          review_state$amended_data[[k]] <- list(likelihood = 3L, severity = 3L, confidence = 3L, notes = "")
        }
      }
      skipped <- length(pending) - approved_count
      msg <- paste(approved_count, "connections approved")
      if (skipped > 0) msg <- paste0(msg, " (", skipped, " excluded items skipped)")
      showNotification(msg, type = "message", duration = 3)
    })

    # Pagination — receives batch key from onclick JS
    observeEvent(input$page_next, {
      info <- input$page_next
      req(info$batch_key)
      bk <- info$batch_key
      page <- review_state$current_page[[bk]] %||% 1
      review_state$current_page[[bk]] <- page + 1
    })

    observeEvent(input$page_prev, {
      info <- input$page_prev
      req(info$batch_key)
      bk <- info$batch_key
      page <- review_state$current_page[[bk]] %||% 1
      review_state$current_page[[bk]] <- max(1, page - 1)
    })

    # Result reactive
    result_reactive <- reactive({
      conn <- connections_reactive()
      keys <- conn_keys()
      if (length(keys) == 0 || length(review_state$approved) == 0) {
        return(list(approved_connections = NULL, connection_properties = NULL))
      }

      approved_mask <- keys %in% review_state$approved
      approved_conn <- conn[approved_mask, c("from", "to", "type"), drop = FALSE]

      approved_idx <- which(approved_mask)
      props <- lapply(seq_along(approved_idx), function(j) {
        i <- approved_idx[j]
        k <- keys[i]
        ad <- review_state$amended_data[[k]]
        data.frame(
          from = conn$from[i],
          to = conn$to[i],
          type = conn$type[i],
          likelihood = ad$likelihood %||% 3L,
          severity = ad$severity %||% 3L,
          confidence = ad$confidence %||% 3L,
          notes = ad$notes %||% "",
          stringsAsFactors = FALSE
        )
      })

      connection_properties <- if (length(props) > 0) do.call(rbind, props) else NULL
      list(approved_connections = approved_conn, connection_properties = connection_properties)
    })

    # Get/set state for persistence (called from non-reactive context)
    get_review_state_fn <- function() {
      list(
        approved = review_state$approved,
        rejected = review_state$rejected,
        amended_data = review_state$amended_data
      )
    }

    set_review_state_fn <- function(saved) {
      if (!is.null(saved)) {
        current_keys <- isolate(conn_keys())
        review_state$approved <- intersect(saved$approved %||% character(0), current_keys)
        review_state$rejected <- intersect(saved$rejected %||% character(0), current_keys)
        valid_keys <- intersect(names(saved$amended_data %||% list()), current_keys)
        review_state$amended_data <- (saved$amended_data %||% list())[valid_keys]
      }
    }

    # Return plain list
    list(
      result = result_reactive,
      get_review_state = get_review_state_fn,
      set_review_state = set_review_state_fn
    )
  })
}

if (exists("bowtie_log")) bowtie_log("Connection review module loaded", level = "info")
