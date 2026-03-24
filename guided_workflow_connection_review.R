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
  card_class <- paste("conn-card", paste0("conn-", status))
  card_id <- ns(paste0("card_", safe_key))

  lik_val <- amended$likelihood %||% 3L
  sev_val <- amended$severity %||% 3L
  conf_val <- amended$confidence %||% 3L
  notes_val <- amended$notes %||% ""

  tags$div(id = card_id, class = card_class,
    tags$div(class = "card-header-text",
      htmltools::HTML(htmltools::htmlEscape(as.character(conn_row$from))), " \u2192 ",
      htmltools::HTML(htmltools::htmlEscape(as.character(conn_row$to)))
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
      tags$button(class = if (status == "approved") "btn btn-success btn-sm" else "btn btn-outline-success btn-sm",
        onclick = sprintf("Shiny.setInputValue('%sapprove_card', {key: '%s', nonce: Math.random()})",
                         ns(""), safe_key),
        icon("check"), " Approve"),
      tags$button(class = if (status == "rejected") "btn btn-danger btn-sm" else "btn btn-outline-danger btn-sm",
        onclick = sprintf("Shiny.setInputValue('%sreject_card', {key: '%s', nonce: Math.random()})",
                         ns(""), safe_key),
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

    # Batch tabs placeholder — Task 3a fills this in
    output$review_batch_tabs <- renderUI({
      conn <- connections_reactive()
      if (is.null(conn) || nrow(conn) == 0) {
        return(div(class = "alert alert-info", "No connections to review. Add elements and connections in previous steps."))
      }
      div(class = "alert alert-secondary", "Connection review cards loading... (batch tab rendering)")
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

      props <- lapply(keys[approved_mask], function(k) {
        ad <- review_state$amended_data[[k]]
        data.frame(
          from = conn$from[keys == k][1],
          to = conn$to[keys == k][1],
          type = conn$type[keys == k][1],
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
