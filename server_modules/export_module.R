# =============================================================================
# Export and Download Handlers Module
# =============================================================================
# Purpose: Handles all export and download functionality for bowtie diagrams and data
# Dependencies: visNetwork, openxlsx, utils.R
# =============================================================================

#' Initialize export module server logic
#'
#' @param input Shiny input object
#' @param output Shiny output object
#' @param session Shiny session object
#' @param getCurrentData Reactive function that returns current data
#' @return NULL (module defines outputs directly)
#' @export
export_module_server <- function(input, output, session, getCurrentData) {

  # Enhanced download bowtie diagram (HTML with interactive features)
  output$downloadBowtie <- downloadHandler(
    filename = function() {
      req(input$selectedProblem)
      paste("enhanced_bowtie_", gsub(" ", "_", input$selectedProblem), "_", Sys.Date(), ".html")
    },
    content = function(file) {
      tryCatch({
        data <- getCurrentData()
        req(data, input$selectedProblem)

        if (!("Central_Problem" %in% names(data)) && "Problem" %in% names(data)) data$Central_Problem <- data$Problem
        problem_data <- data[data$Central_Problem == input$selectedProblem, ]
        nodes <- create_bowtie_nodes_fixed(problem_data, input$selectedProblem, 50, FALSE, TRUE)
        edges <- create_bowtie_edges_fixed(problem_data, TRUE)

        network <- visNetwork(nodes, edges,
                            main = paste("🌟 Enhanced Environmental Bowtie Analysis with Bayesian Networks:", input$selectedProblem),
                            submain = paste("Generated on", Sys.Date(), "- with Bayesian network support"),
                            footer = "🔧 ENHANCED: Activities → Pressures → Controls → Escalation → Central Problem → Mitigation → Consequences + Bayesian Networks") %>%
          visNodes(borderWidth = 2, shadow = list(enabled = TRUE, size = 5),
                  font = list(color = "#2C3E50", face = "Arial")) %>%
          visEdges(arrows = list(to = list(enabled = TRUE, scaleFactor = 1)),
                  smooth = list(enabled = TRUE, type = "curvedCW", roundness = 0.2)) %>%
          visLayout(randomSeed = 123, improvedLayout = FALSE) %>%
          visPhysics(enabled = FALSE, stabilization = FALSE) %>%
          visLegend(useGroups = FALSE, addNodes = list(
            list(label = "Activities (Human Actions)",
                 color = "#8E44AD", shape = "diamond", size = 15),
            list(label = "Pressures (Environmental Threats)",
                 color = "#E74C3C", shape = "triangle", size = 15),
            list(label = "Preventive Controls",
                 color = "#27AE60", shape = "square", size = 15),
            list(label = "Escalation Factors",
                 color = "#F39C12", shape = "triangleDown", size = 15),
            list(label = "Central Problem (Main Risk)",
                 color = "#C0392B", shape = "star", size = 18),
            list(label = "Protective Mitigation",
                 color = "#3498DB", shape = "square", size = 15),
            list(label = "Consequences (Impacts)",
                 color = "#E67E22", shape = "hexagon", size = 15)
          ), position = "right", width = 0.25, ncol = 1)

        visSave(network, file, selfcontained = TRUE)
      }, error = function(e) {
        log_error(paste("[EXPORT] HTML export failed:", e$message))
        writeLines(paste0("<html><body><h1>Export Failed</h1><p>",
                         htmltools::htmlEscape(e$message),
                         "</p></body></html>"), file)
      })
    },
    contentType = "text/html"
  )

  # Download bowtie as JPEG with white background
  output$downloadBowtieJPEG <- downloadHandler(
    filename = function() {
      req(input$selectedProblem)
      paste0("bowtie_", gsub(" ", "_", input$selectedProblem), "_", Sys.Date(), ".jpeg")
    },
    content = function(file) {
      data <- getCurrentData()
      req(data, input$selectedProblem, input$nodeSize, input$showRiskLevels, input$showBarriers)

      if (!("Central_Problem" %in% names(data)) && "Problem" %in% names(data)) data$Central_Problem <- data$Problem
      problem_data <- data[data$Central_Problem == input$selectedProblem, ]
      nodes <- create_bowtie_nodes_fixed(problem_data, input$selectedProblem, input$nodeSize,
                                     input$showRiskLevels, input$showBarriers)
      edges <- create_bowtie_edges_fixed(problem_data, input$showBarriers)

      network <- visNetwork(nodes, edges,
                          main = paste("Environmental Bowtie Analysis:", input$selectedProblem),
                          height = "800px", width = "1200px", background = "#FFFFFF") %>%
        visNodes(borderWidth = 2, shadow = list(enabled = TRUE, size = 5),
                font = list(color = "#2C3E50", face = "Arial", size = 14)) %>%
        visEdges(arrows = list(to = list(enabled = TRUE, scaleFactor = 1)),
                smooth = list(enabled = TRUE, type = "curvedCW", roundness = 0.2)) %>%
        visLayout(randomSeed = 123, improvedLayout = FALSE) %>%
        visPhysics(enabled = FALSE, stabilization = FALSE) %>%
        visInteraction(navigationButtons = FALSE, dragNodes = FALSE,
                      dragView = FALSE, zoomView = FALSE)

      temp_html <- tempfile(fileext = ".html")
      on.exit(unlink(temp_html, force = TRUE), add = TRUE)
      visSave(network, temp_html, selfcontained = TRUE)

      if (requireNamespace("webshot2", quietly = TRUE)) {
        tryCatch({
          webshot2::webshot(temp_html, file, delay = 3, vwidth = 1200, vheight = 800)
        }, error = function(e) {
          log_error(paste("JPEG export error:", e$message))
          tryCatch({
            jpeg(file, width = 800, height = 200, quality = 90)
            on.exit(dev.off(), add = TRUE)
            plot.new()
            text(0.5, 0.5, paste("Export failed:", e$message), cex = 1.2)
          }, error = function(e2) {
            log_error(paste("JPEG fallback failed:", e2$message))
            writeLines(paste("Export failed:", e$message), file)
          })
        })
      } else {
        tryCatch({
          jpeg(file, width = 800, height = 200, quality = 90)
          on.exit(dev.off(), add = TRUE)
          plot.new()
          text(0.5, 0.5, "Image export requires webshot2 package.\nPlease ask your administrator to install it.", cex = 1.2)
        }, error = function(e2) {
          log_error(paste("JPEG fallback failed:", e2$message))
          writeLines("Image export not available", file)
        })
      }
    }
  )

  # Download bowtie as PNG with white background (for readability)
  output$downloadBowtiePNG <- downloadHandler(
    filename = function() {
      req(input$selectedProblem)
      paste0("bowtie_", gsub(" ", "_", input$selectedProblem), "_", Sys.Date(), ".png")
    },
    content = function(file) {
      data <- getCurrentData()
      req(data, input$selectedProblem, input$nodeSize, input$showRiskLevels, input$showBarriers)

      if (!("Central_Problem" %in% names(data)) && "Problem" %in% names(data)) data$Central_Problem <- data$Problem
      problem_data <- data[data$Central_Problem == input$selectedProblem, ]
      nodes <- create_bowtie_nodes_fixed(problem_data, input$selectedProblem, input$nodeSize,
                                     input$showRiskLevels, input$showBarriers)
      edges <- create_bowtie_edges_fixed(problem_data, input$showBarriers)

      network <- visNetwork(nodes, edges,
                          main = paste("Environmental Bowtie Analysis:", input$selectedProblem),
                          height = "800px", width = "1200px", background = "#FFFFFF") %>%
        visNodes(borderWidth = 2, shadow = list(enabled = TRUE, size = 5),
                font = list(color = "#2C3E50", face = "Arial", size = 14)) %>%
        visEdges(arrows = list(to = list(enabled = TRUE, scaleFactor = 1)),
                smooth = list(enabled = TRUE, type = "curvedCW", roundness = 0.2)) %>%
        visLayout(randomSeed = 123, improvedLayout = FALSE) %>%
        visPhysics(enabled = FALSE, stabilization = FALSE) %>%
        visInteraction(navigationButtons = FALSE, dragNodes = FALSE,
                      dragView = FALSE, zoomView = FALSE)

      temp_html <- tempfile(fileext = ".html")
      on.exit(unlink(temp_html, force = TRUE), add = TRUE)
      visSave(network, temp_html, selfcontained = TRUE)

      if (requireNamespace("webshot2", quietly = TRUE)) {
        tryCatch({
          webshot2::webshot(temp_html, file, delay = 3, vwidth = 1200, vheight = 800)
        }, error = function(e) {
          log_error(paste("PNG export error:", e$message))
          tryCatch({
            png(file, width = 800, height = 200)
            on.exit(dev.off(), add = TRUE)
            plot.new()
            text(0.5, 0.5, paste("Export failed:", e$message), cex = 1.2)
          }, error = function(e2) {
            log_error(paste("PNG fallback failed:", e2$message))
            writeLines(paste("Export failed:", e$message), file)
          })
        })
      } else {
        tryCatch({
          png(file, width = 800, height = 200)
          on.exit(dev.off(), add = TRUE)
          plot.new()
          text(0.5, 0.5, "Image export requires webshot2 package.\nPlease ask your administrator to install it.", cex = 1.2)
        }, error = function(e2) {
          log_error(paste("PNG fallback failed:", e2$message))
          writeLines("Image export not available", file)
        })
      }
    }
  )

  # Download data as CSV
  output$downloadData <- downloadHandler(
    filename = function() {
      paste0("bowtie_data_", Sys.Date(), ".csv")
    },
    content = function(file) {
      data <- getCurrentData()
      if (!is.null(data) && nrow(data) > 0) {
        text_cols <- names(data)[sapply(data, is.character)]
        for (col in text_cols) {
          data[[col]] <- sanitize_excel_text(data[[col]])
        }
        write.csv(data, file, row.names = FALSE)
      } else {
        # Write empty CSV with message
        write.csv(data.frame(Message = "No data available"), file, row.names = FALSE)
      }
    }
  )

  # Download data as Excel
  output$downloadExcel <- downloadHandler(
    filename = function() {
      paste0("bowtie_data_", Sys.Date(), ".xlsx")
    },
    content = function(file) {
      data <- getCurrentData()
      if (!is.null(data) && nrow(data) > 0) {
        text_cols <- names(data)[sapply(data, is.character)]
        for (col in text_cols) {
          data[[col]] <- sanitize_excel_text(data[[col]])
        }
        write.xlsx(data, file, rowNames = FALSE)
      } else {
        # Write empty Excel with message
        write.xlsx(data.frame(Message = "No data available"), file, rowNames = FALSE)
      }
    }
  )

  # Return NULL - this module defines outputs only
  invisible(NULL)
}
