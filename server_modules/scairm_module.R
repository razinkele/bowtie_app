# =============================================================================
# Server Module - SCAIRM workbook check
# =============================================================================
# Purpose: Upload a SCAIRM scoring workbook (Baltic template), validate it
#          against the scales of Piet et al. (2023) and show impact risk per
#          chain and per ecosystem component.
# Dependencies: scairm_workbook.R (read/validate/compute), readxl, DT,
#               shinycssloaders, bs4Dash
# Note: English-only for now; labels are not yet in translations_data.R.
# =============================================================================

SCAIRM_HAZARD_UNIT_CHOICES <- c(
  "Percent (0.01 = 0.0001)" = "percent",
  "Fraction (as written)" = "fraction",
  "Mixed (values up to 1 are fractions, larger are percent)" = "mixed"
)

#' UI for the SCAIRM workbook check page.
#' @param id module id
scairm_module_ui <- function(id) {
  ns <- NS(id)
  tagList(
    h2(tagList(icon("water"), "SCAIRM Workbook Check"), class = "mb-4"),
    fluidRow(
      column(4,
        bs4Dash::box(
          title = tagList(icon("file-excel"), "Workbook"),
          status = "primary", solidHeader = TRUE, width = 12,
          fileInput(ns("file"), "SCAIRM scoring workbook (.xlsx)",
                    accept = ".xlsx"),
          selectInput(ns("sheet"), "Scoring sheet",
                      choices = c("Detect automatically" = "")),
          radioButtons(ns("hazard_units"), "Read Hazard values as",
                       choices = SCAIRM_HAZARD_UNIT_CHOICES,
                       selected = "percent"),
          tags$small(class = "text-muted",
            "Extent, Dispersal and Magnitude are read as percentages, ",
            "Behaviour as a fraction and Resilience in years. Method: ",
            tags$a(href = "https://doi.org/10.1016/j.ecolind.2023.111157",
                   target = "_blank", "Piet et al. (2023)"), ".")
        )
      ),
      column(8,
        bs4Dash::box(
          title = tagList(icon("clipboard-check"), "Summary"),
          status = "info", solidHeader = TRUE, width = 12,
          uiOutput(ns("status"))
        )
      )
    ),
    bs4Dash::box(
      title = tagList(icon("table"), "Results"),
      status = "primary", solidHeader = TRUE, width = 12, maximizable = TRUE,
      tabsetPanel(
        tabPanel("Component ranking",
          br(),
          shinycssloaders::withSpinner(DT::DTOutput(ns("ranking"))),
          downloadButton(ns("download_ranking"), "Download ranking (CSV)",
                         class = "btn-sm mt-2")
        ),
        tabPanel("Issues",
          br(),
          DT::DTOutput(ns("issue_summary")),
          hr(),
          DT::DTOutput(ns("issues")),
          downloadButton(ns("download_issues"), "Download issues (CSV)",
                         class = "btn-sm mt-2")
        ),
        tabPanel("Scored chains",
          br(),
          DT::DTOutput(ns("chains")),
          downloadButton(ns("download_chains"), "Download chains (CSV)",
                         class = "btn-sm mt-2")
        )
      )
    )
  )
}

#' Server for the SCAIRM workbook check page.
#' @param id module id
scairm_module_server <- function(id) {
  moduleServer(id, function(input, output, session) {

    observeEvent(input$file, {
      sheets <- tryCatch(readxl::excel_sheets(input$file$datapath[1]),
                         error = function(e) character())
      updateSelectInput(session, "sheet",
                        choices = c("Detect automatically" = "", sheets),
                        selected = "")
    })

    result <- reactive({
      f <- input$file
      if (is.null(f) || nrow(f) == 0) return(NULL)
      path <- f$datapath[1]
      basin <- tools::file_path_sans_ext(f$name[1])
      units <- input$hazard_units %||% "percent"
      tryCatch({
        sheet <- input$sheet
        if (is.null(sheet) || !nzchar(sheet) ||
            !sheet %in% readxl::excel_sheets(path)) {
          sheet <- NULL
        }
        chains <- read_scairm_workbook(path, sheet = sheet, basin = basin,
                                       hazard_units = units)
        issues <- validate_scairm_chains(chains)
        chains <- compute_scairm_ir(chains)
        agg <- aggregate_scairm_ir(chains)
        log_info(sprintf("SCAIRM check: %s [%s], %d chains, %d scored",
                         basin, chains$source_sheet[1], nrow(chains),
                         sum(!is.na(chains$impact_risk))))
        list(error = NULL, basin = basin,
             sheet = if (nrow(chains)) chains$source_sheet[1] else sheet,
             hazard_units = units, chains = chains, issues = issues,
             issue_summary = summarise_scairm_issues(issues),
             ranking = agg$by_ec, ecosystem_mean = agg$ecosystem_mean)
      }, error = function(e) {
        msg <- gsub(basename(path), f$name[1], conditionMessage(e), fixed = TRUE)
        log_warning(paste("SCAIRM check failed:", msg))
        list(error = msg, basin = basin)
      })
    })

    scored_chains <- reactive({
      r <- result()
      req(r, is.null(r$error))
      d <- r$chains[!is.na(r$chains$impact_risk), , drop = FALSE]
      d[order(-d$impact_risk), , drop = FALSE]
    })

    output$status <- renderUI({
      r <- result()
      if (is.null(r)) {
        return(p(class = "text-muted",
                 "Upload a SCAIRM scoring workbook to check it."))
      }
      if (!is.null(r$error)) {
        return(div(class = "alert alert-danger", icon("triangle-exclamation"),
                   " ", r$error,
                   p(class = "mb-0 mt-2",
                     "Choose the scoring sheet from the list on the left.")))
      }
      sev <- table(factor(r$issues$severity, c("error", "warning", "info")))
      n_scored <- sum(!is.na(r$chains$impact_risk))
      stat <- function(value, label, cls) {
        column(3, div(class = "text-center p-2 border rounded",
                      h4(value, class = paste("mb-0", cls)),
                      tags$small(label)))
      }
      tagList(
        fluidRow(
          stat(sprintf("%d / %d", n_scored, nrow(r$chains)),
               "chains with impact risk", "text-primary"),
          stat(sev[["error"]], "errors", "text-danger"),
          stat(sev[["warning"]], "warnings", "text-warning"),
          stat(if (is.na(r$ecosystem_mean)) "-" else
                 sprintf("%.3f", r$ecosystem_mean),
               sprintf("mean impact risk (%d components)", nrow(r$ranking)),
               "text-info")
        ),
        p(class = "mt-3 mb-0 text-muted",
          sprintf("%s, sheet '%s'. Hazard read as %s. %d chains lack inputs (%d info notes).",
                  r$basin, r$sheet, r$hazard_units,
                  nrow(r$chains) - n_scored, sev[["info"]]))
      )
    })

    dt <- function(d, ...) {
      DT::datatable(d, rownames = FALSE, escape = TRUE, filter = "top",
                    options = list(pageLength = 15), ...)
    }

    output$ranking <- DT::renderDT({
      r <- result()
      req(r, is.null(r$error))
      dt(r$ranking[, c("ec", "impact_risk", "n_pressures")],
         colnames = c("Ecosystem component", "Impact risk", "Pressures")) |>
        DT::formatRound("impact_risk", 3) |>
        DT::formatStyle("impact_risk",
                        background = DT::styleColorBar(c(0, 1), "#f5b7a8"),
                        backgroundSize = "98% 70%",
                        backgroundRepeat = "no-repeat",
                        backgroundPosition = "center")
    })

    output$issue_summary <- DT::renderDT({
      r <- result()
      req(r, is.null(r$error))
      DT::datatable(r$issue_summary, rownames = FALSE, escape = TRUE,
                    colnames = c("Severity", "Field", "Issue", "Count"),
                    options = list(dom = "t", pageLength = 50))
    })

    output$issues <- DT::renderDT({
      r <- result()
      req(r, is.null(r$error))
      dt(r$issues[, c("row", "severity", "field", "value", "issue")],
         colnames = c("Row", "Severity", "Field", "Value", "Issue"))
    })

    output$chains <- DT::renderDT({
      d <- scored_chains()
      cols <- c("row", "activity", "pressure", "ec", "mechanism", "exposure",
                "effect_potential", "impact_risk")
      dt(d[, cols], colnames = c("Row", "Activity", "Pressure",
                                 "Ecosystem component", "Mechanism",
                                 "Exposure", "Effect potential", "Impact risk")) |>
        DT::formatRound(c("exposure", "effect_potential", "impact_risk"), 4)
    })

    file_stem <- function() {
      r <- result()
      gsub("[^A-Za-z0-9_-]+", "_", if (is.null(r)) "scairm" else r$basin)
    }
    csv_download <- function(suffix, data_fn) {
      downloadHandler(
        filename = function() paste0(file_stem(), "_", suffix, ".csv"),
        content = function(file) {
          utils::write.csv(data_fn(), file, row.names = FALSE, na = "")
        }
      )
    }
    output$download_issues <- csv_download("issues", function() result()$issues)
    output$download_chains <- csv_download("chains_ir", scored_chains)
    output$download_ranking <- csv_download("ec_ranking", function() result()$ranking)

    invisible(result)
  })
}
