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

if (exists("bowtie_log")) bowtie_log("Connection review module helpers loaded", level = "debug")
