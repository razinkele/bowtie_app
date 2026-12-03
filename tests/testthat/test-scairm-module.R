# =============================================================================
# SCAIRM workbook check page (server_modules/scairm_module.R)
# =============================================================================

suppressWarnings(suppressPackageStartupMessages(library(shiny)))   # the app attaches it in global.R
source(file.path(find_app_root(), "scairm_workbook.R"), local = FALSE)
source(file.path(find_app_root(), "server_modules", "scairm_module.R"),
       local = FALSE)

# A workbook in the Baltic template layout, written to a temp file.
module_wb <- function(sheet = "Scoring_cleaned") {
  rows <- data.frame(
    Activity = c("Aggregate Extraction", "Agriculture run-off", "Agriculture run-off"),
    pressure = c("Turbidity sand extraction", "Anoxia background", "Anoxia background"),
    `EC group` = c("Fish", "Habitat", "Fish"),
    ec = c("Herring", "Soft bottom deep", "Cod"),
    Extent = c("37", "100", "67"), Dispersal = c("5", "5", "5"),
    Frequency = c("30", "NA", "30"), Hazard = c("1", "100", "0.001"),
    Magnitude = c("10", "100", "100"), Behaviour = c("0.5", "1", "0.05"),
    Resilience = c("6", "6", "6"),
    check.names = FALSE, stringsAsFactors = FALSE
  )
  path <- tempfile(fileext = ".xlsx")
  wb <- openxlsx::createWorkbook()
  openxlsx::addWorksheet(wb, "Instructions")
  openxlsx::addWorksheet(wb, sheet)
  openxlsx::writeData(wb, sheet, rows)
  openxlsx::saveWorkbook(wb, path)
  path
}

upload <- function(path, name = "Central Baltic.xlsx") {
  data.frame(name = name, size = file.size(path), type = "", datapath = path,
             stringsAsFactors = FALSE)
}

test_that("UI namespaces its inputs", {
  html <- as.character(scairm_module_ui("scairm"))
  expect_match(html, "scairm-file")
  expect_match(html, "scairm-sheet")
  expect_match(html, "scairm-hazard_units")
})

test_that("nothing is computed before a workbook is uploaded", {
  shiny::testServer(scairm_module_server, args = list(), {
    expect_null(result())
  })
})

test_that("an uploaded workbook is read, validated and scored", {
  path <- module_wb()
  shiny::testServer(scairm_module_server, args = list(), {
    session$setInputs(file = upload(path), sheet = "", hazard_units = "percent")
    r <- result()
    expect_null(r$error)
    expect_equal(r$basin, "Central Baltic")        # from the file name, not the temp path
    expect_equal(r$sheet, "Scoring_cleaned")
    expect_equal(nrow(r$chains), 3L)
    expect_equal(sum(!is.na(r$chains$impact_risk)), 3L)
    expect_equal(r$ranking$ec[1], "Soft bottom deep")
    expect_true(any(r$issues$field == "hazard" & r$issues$severity == "error"))
    expect_equal(r$issue_summary$severity[1], "error")
  })
})

test_that("the hazard units reading changes the result", {
  path <- module_wb()
  shiny::testServer(scairm_module_server, args = list(), {
    session$setInputs(file = upload(path), sheet = "", hazard_units = "percent")
    pct <- result()$chains$hazard
    session$setInputs(hazard_units = "mixed")
    expect_equal(pct, c(0.01, 1, 0.00001))
    expect_equal(result()$chains$hazard, c(1, 1, 0.001))
    expect_false(any(result()$issues$field == "hazard"))
  })
})

test_that("a workbook without a cleaned sheet gives a message, not a crash", {
  path <- module_wb(sheet = "scoring")
  shiny::testServer(scairm_module_server, args = list(), {
    session$setInputs(file = upload(path), sheet = "", hazard_units = "percent")
    expect_match(result()$error, "scoring")
    expect_match(result()$error, "Central Baltic.xlsx", fixed = TRUE)
    expect_null(result()$chains)
    session$setInputs(sheet = "scoring")
    expect_null(result()$error)
    expect_equal(result()$sheet, "scoring")
  })
})

test_that("a sheet name from another workbook falls back to detection", {
  path <- module_wb()
  shiny::testServer(scairm_module_server, args = list(), {
    session$setInputs(file = upload(path), sheet = "Copy of scoring",
                      hazard_units = "percent")
    expect_equal(result()$sheet, "Scoring_cleaned")
  })
})

test_that("the issues download writes every issue", {
  path <- module_wb()
  shiny::testServer(scairm_module_server, args = list(), {
    session$setInputs(file = upload(path), sheet = "", hazard_units = "percent")
    out <- utils::read.csv(output$download_issues, stringsAsFactors = FALSE)
    expect_equal(nrow(out), nrow(result()$issues))
    chains <- utils::read.csv(output$download_chains, stringsAsFactors = FALSE)
    expect_equal(nrow(chains), 3L)
  })
})
