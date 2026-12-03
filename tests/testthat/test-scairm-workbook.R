# =============================================================================
# SCAIRM scoring-workbook reader / validator / Impact Risk calculator tests
# Sources ONLY scairm_workbook.R (no Shiny). Formulas: Piet et al. (2023),
# Ecological Indicators 157, 111157. Expected values below were computed by
# hand from the paper's formulas, not from the module.
# =============================================================================

source(file.path(find_app_root(), "scairm_workbook.R"), local = FALSE)

# ---- Fixture helpers --------------------------------------------------------

# One chain row in already-converted (fraction) units.
chain_row <- function(activity = "A", pressure = "P", ec = "EC1",
                      extent = 1, dispersal = 0, frequency = NA,
                      hazard = 1, magnitude = 1, behaviour = 1,
                      resilience_years = 6, ec_group = "Fish") {
  data.frame(
    basin = "Test", source_sheet = "Scoring_cleaned", row = 2L,
    activity = activity, pressure = pressure, ec_group = ec_group, ec = ec,
    extent = extent, dispersal = dispersal, frequency = frequency,
    hazard = hazard, magnitude = magnitude, behaviour = behaviour,
    resilience_years = resilience_years,
    mechanism = if (is.na(frequency)) "continuous" else "intermittent",
    stringsAsFactors = FALSE
  )
}

# Write a sheet of raw (workbook-unit) values to a temp xlsx; returns path.
write_wb <- function(rows, sheet = "Scoring_cleaned", header = NULL) {
  path <- tempfile(fileext = ".xlsx")
  wb <- openxlsx::createWorkbook()
  openxlsx::addWorksheet(wb, "Instructions")
  openxlsx::writeData(wb, "Instructions", data.frame(x = "ignore me"))
  openxlsx::addWorksheet(wb, sheet)
  if (!is.null(header)) names(rows) <- header
  openxlsx::writeData(wb, sheet, rows)
  openxlsx::saveWorkbook(wb, path)
  path
}

# Raw rows in the Central/Bothnia layout (has an EC group column).
central_rows <- function() {
  data.frame(
    Activity = c("Aggregate Extraction", "Aggregate Extraction", "Agriculture run-off"),
    pressure = c("Turbidity sand extraction", "Turbidity sand extraction", "Anoxia background"),
    `EC group` = c("Fish", "Fish", "Habitat"),
    ec = c("Herring", "Sprat", "Soft bottom deep"),
    Extent = c("37", "1", "100"),
    Dispersal = c("5", "5", "5"),
    Frequency = c("30", "50", "NA"),
    Hazard = c("1", "0.01", "100"),
    Magnitude = c("10", "1", "100"),
    Behaviour = c("0.5", "0.005", "1"),
    Resilience = c("6", "1", "6"),
    check.names = FALSE, stringsAsFactors = FALSE
  )
}

# ---- compute_scairm_ir: single chains ---------------------------------------

test_that("intermittent chain matches the paper's formulas", {
  ch <- chain_row(extent = 0.37, dispersal = 0.05, frequency = 30,
                  hazard = 0.01, magnitude = 0.1, behaviour = 0.5,
                  resilience_years = 6)
  out <- compute_scairm_ir(ch)
  expect_equal(out$exposure, 0.4015, tolerance = 1e-12)
  expect_equal(out$resistance, 0.98510824420837007, tolerance = 1e-12)
  expect_equal(out$depletion_rate, 0.01500375125046722, tolerance = 1e-12)
  expect_equal(out$recovery_rate, 0.65200383423802433, tolerance = 1e-12)
  expect_equal(out$effect_potential, 0.02249412387038902, tolerance = 1e-12)
  expect_equal(out$impact_risk, 0.00903139073396119, tolerance = 1e-12)
})

test_that("continuous chain ignores Behaviour and Frequency (B = F = 1)", {
  ch <- chain_row(extent = 0.67, dispersal = 0, frequency = NA,
                  hazard = 0.1, magnitude = 0.5, behaviour = 0.005,
                  resilience_years = 55)
  out <- compute_scairm_ir(ch)
  expect_equal(out$resistance, 0.95, tolerance = 1e-12)
  expect_equal(out$effect_potential, 0.41899102692164, tolerance = 1e-12)
  expect_equal(out$impact_risk, 0.67 * 0.41899102692164, tolerance = 1e-12)
})

test_that("zero resistance gives effect potential 1, not NaN", {
  out <- compute_scairm_ir(chain_row(hazard = 1, magnitude = 1, extent = 1))
  expect_equal(out$resistance, 0)
  expect_equal(out$effect_potential, 1)
  expect_equal(out$impact_risk, 1)
})

test_that("frequency 0 gives impact risk 0", {
  out <- compute_scairm_ir(chain_row(frequency = 0, hazard = 0.1, magnitude = 1))
  expect_equal(out$impact_risk, 0)
})

test_that("incomplete chains get NA impact risk", {
  out <- compute_scairm_ir(chain_row(hazard = NA))
  expect_true(is.na(out$impact_risk))
})

# ---- aggregate_scairm_ir: SM3 -----------------------------------------------

test_that("aggregation sums within a pressure and combines across pressures", {
  ch <- rbind(
    chain_row(activity = "A1", pressure = "P1", ec = "EC1"),
    chain_row(activity = "A2", pressure = "P1", ec = "EC1"),
    chain_row(activity = "A1", pressure = "P2", ec = "EC1"),
    chain_row(activity = "A1", pressure = "P1", ec = "EC2")
  )
  ch$impact_risk <- c(0.1, 0.2, 0.5, 0.4)
  agg <- aggregate_scairm_ir(ch)
  ec1 <- agg$by_ec[agg$by_ec$ec == "EC1", ]
  ec2 <- agg$by_ec[agg$by_ec$ec == "EC2", ]
  expect_equal(ec1$impact_risk, 1 - (1 - 0.3) * (1 - 0.5))
  expect_equal(ec1$n_pressures, 2L)
  expect_equal(ec2$impact_risk, 0.4)
  expect_equal(agg$ecosystem_mean, mean(c(0.65, 0.4)))
  expect_equal(agg$by_ec$ec[1], "EC1")   # sorted, highest first
})

test_that("pressure sums above 1 are capped before combining", {
  ch <- rbind(chain_row(activity = "A1"), chain_row(activity = "A2"))
  ch$impact_risk <- c(0.8, 0.7)
  agg <- aggregate_scairm_ir(ch)
  expect_equal(agg$by_ec$impact_risk, 1)
  expect_equal(agg$by_pressure_ec$impact_risk_sum, 1.5)
})

test_that("chains without impact risk are left out of aggregation", {
  ch <- rbind(chain_row(ec = "EC1"), chain_row(ec = "EC2"))
  ch$impact_risk <- c(0.3, NA)
  agg <- aggregate_scairm_ir(ch)
  expect_equal(agg$by_ec$ec, "EC1")
})

# ---- read_scairm_workbook ---------------------------------------------------

test_that("reads the cleaned sheet and converts percentages to fractions", {
  ch <- read_scairm_workbook(write_wb(central_rows()), basin = "Central")
  expect_equal(nrow(ch), 3L)
  expect_equal(ch$basin, rep("Central", 3))
  expect_equal(ch$source_sheet, rep("Scoring_cleaned", 3))
  expect_equal(ch$ec_group, c("Fish", "Fish", "Habitat"))
  expect_equal(ch$extent, c(0.37, 0.01, 1))
  expect_equal(ch$dispersal, c(0.05, 0.05, 0.05))
  expect_equal(ch$hazard, c(0.01, 0.0001, 1))
  expect_equal(ch$magnitude, c(0.1, 0.01, 1))
  expect_equal(ch$behaviour, c(0.5, 0.005, 1))      # already a fraction
  expect_equal(ch$resilience_years, c(6, 1, 6))      # years, unchanged
  expect_equal(ch$frequency, c(30, 50, NA))
  expect_equal(ch$mechanism, c("intermittent", "intermittent", "continuous"))
  expect_equal(ch$row, 2:4)                          # spreadsheet row numbers
})

test_that("handles the Riga layout: no EC group, blank column, lower-case header", {
  raw <- central_rows()[, -3]
  raw <- cbind(raw[, 1:3], blank = NA, raw[, 4:10])
  hdr <- c("activity", "pressure", "ec", "", "Extent", "Dispersal",
           "Frequency", "Hazard", "Magnitude", "Behaviour", "Resilience")
  ch <- read_scairm_workbook(write_wb(raw, sheet = "scoring_cleaned", header = hdr))
  expect_true(all(is.na(ch$ec_group)))
  expect_equal(ch$ec, c("Herring", "Sprat", "Soft bottom deep"))
  expect_equal(ch$extent, c(0.37, 0.01, 1))
})

test_that("a blank first header is taken as the activity column", {
  raw <- central_rows()[, -3]
  hdr <- c("", "pressure", "ec", "Extent", "Dispersal", "Frequency",
           "Hazard", "Magnitude", "Behaviour", "Resilience")
  ch <- read_scairm_workbook(write_wb(raw, sheet = "scoring", header = hdr),
                             sheet = "scoring")
  expect_equal(ch$activity, c("Aggregate Extraction", "Aggregate Extraction",
                              "Agriculture run-off"))
})

test_that("hazard units can be read as fractions or mixed", {
  path <- write_wb(central_rows())
  frac <- read_scairm_workbook(path, hazard_units = "fraction")
  expect_equal(frac$hazard, c(1, 0.01, 100))
  mixed <- read_scairm_workbook(path, hazard_units = "mixed")
  expect_equal(mixed$hazard, c(1, 0.01, 1))
})

test_that("errors clearly when no cleaned scoring sheet exists", {
  path <- write_wb(central_rows(), sheet = "something else")
  expect_error(read_scairm_workbook(path), "scoring")
})

test_that("a sheet without the scoring columns is refused, naming what is missing", {
  raw <- central_rows()[, c("Activity", "pressure", "ec", "Extent")]
  path <- write_wb(raw, sheet = "pressures")
  expect_error(read_scairm_workbook(path, sheet = "pressures"),
               "missing columns.*dispersal.*resilience")
})

test_that("an explicit sheet name overrides detection", {
  path <- write_wb(central_rows(), sheet = "Copy of scoring")
  expect_equal(nrow(read_scairm_workbook(path, sheet = "Copy of scoring")), 3L)
})

# ---- validate_scairm_chains -------------------------------------------------

issues_for <- function(rows, ...) {
  validate_scairm_chains(read_scairm_workbook(write_wb(rows), ...))
}

test_that("a clean workbook has no errors", {
  iss <- issues_for(central_rows())
  expect_s3_class(iss, "data.frame")
  expect_equal(sum(iss$severity == "error"), 0L)
})

test_that("off-scale values are errors naming row and field", {
  raw <- central_rows()
  raw$Extent[2] <- "50"
  iss <- issues_for(raw)
  hit <- iss[iss$field == "extent" & iss$severity == "error", ]
  expect_equal(nrow(hit), 1L)
  expect_equal(hit$row, 3L)
  expect_match(hit$issue, "scale")
})

test_that("hazard 0.001 is off scale as percent but on scale as fraction", {
  raw <- central_rows()
  raw$Hazard[1] <- "0.001"
  pct <- issues_for(raw)
  expect_true(any(pct$field == "hazard" & pct$row == 2L & pct$severity == "error"))
  frac <- issues_for(raw, hazard_units = "mixed")
  expect_false(any(frac$field == "hazard" & frac$row == 2L))
})

test_that("text in a score column is an error, not a silent NA", {
  raw <- central_rows()
  raw$Magnitude[1] <- "high"
  iss <- issues_for(raw)
  hit <- iss[iss$field == "magnitude" & iss$row == 2L, ]
  expect_equal(hit$severity, "error")
  expect_match(hit$issue, "not a number")
})

test_that("frequency 0 is flagged because it zeroes impact risk", {
  raw <- central_rows()
  raw$Frequency[1] <- "0"
  iss <- issues_for(raw)
  expect_true(any(iss$field == "frequency" & iss$row == 2L &
                    iss$severity == "warning"))
})

test_that("blank frequency in a scored row is flagged; text NA is not", {
  raw <- central_rows()
  raw$Frequency[1] <- NA
  iss <- issues_for(raw)
  expect_true(any(iss$field == "frequency" & iss$row == 2L &
                    grepl("blank", iss$issue)))
  expect_false(any(iss$field == "frequency" & iss$row == 4L))
})

test_that("missing inputs are reported as incomplete", {
  raw <- central_rows()
  raw$Hazard[2] <- NA
  iss <- issues_for(raw)
  hit <- iss[iss$row == 3L & iss$field == "hazard", ]
  expect_equal(hit$severity, "info")
  expect_match(hit$issue, "missing")
})

test_that("duplicate chains with conflicting scores are flagged", {
  raw <- rbind(central_rows(), central_rows()[1, ])
  raw$Extent[4] <- "67"
  iss <- issues_for(raw)
  hit <- iss[grepl("duplicate", iss$issue), ]
  expect_equal(hit$severity, "error")
  expect_match(hit$value, "rows 2, 5")
})

test_that("rows with a blank label are counted, not checked for duplicates", {
  raw <- rbind(central_rows(), central_rows()[1, ])
  raw$Activity[c(1, 4)] <- NA
  raw$Extent[4] <- "67"
  iss <- issues_for(raw)
  expect_false(any(grepl("conflicting", iss$issue)))
  hit <- iss[iss$field == "activity", ]
  expect_equal(hit$severity, "warning")
  expect_equal(hit$value, "2 rows")
})

test_that("an ecosystem component with several resilience values is flagged", {
  raw <- rbind(central_rows(), central_rows()[1, ])
  raw$pressure[4] <- "Other pressure"
  raw$Resilience[4] <- "55"
  iss <- issues_for(raw)
  hit <- iss[iss$field == "resilience_years", ]
  expect_equal(hit$value, "Herring: 6, 55")
  expect_equal(hit$severity, "warning")
})

# ---- summarise_scairm_issues ------------------------------------------------

test_that("issues are grouped by severity, field and issue, errors first", {
  iss <- data.frame(
    basin = "B", row = c(2L, 3L, 4L, 5L, NA),
    field = c("hazard", "hazard", "extent", "frequency", "resilience_years"),
    value = c("1e-05", "1e-05", "0.5", "0", "Cod: 1, 6"),
    severity = c("error", "error", "error", "warning", "warning"),
    issue = c("off scale", "off scale", "off scale", "frequency 0", "several"),
    stringsAsFactors = FALSE
  )
  s <- summarise_scairm_issues(iss)
  expect_equal(names(s), c("severity", "field", "issue", "count"))
  expect_equal(s$field, c("hazard", "extent", "frequency", "resilience_years"))
  expect_equal(s$count, c(2L, 1L, 1L, 1L))
})

test_that("summarising no issues gives an empty table with the same columns", {
  s <- summarise_scairm_issues(validate_scairm_chains(
    read_scairm_workbook(write_wb(central_rows()))))
  expect_equal(nrow(s), 0L)
  expect_equal(names(s), c("severity", "field", "issue", "count"))
})

# ---- Real workbooks (user data; skipped when absent) ------------------------

test_that("Central Baltic workbook computes and ranks (if present)", {
  path <- file.path(find_app_root(), "SCAIRM",
                    "Template pressures_ec_Central_Baltic.xlsx")
  skip_if_not(file.exists(path), "SCAIRM workbooks not present")
  ch <- compute_scairm_ir(read_scairm_workbook(path, basin = "Central"))
  expect_gt(nrow(ch), 5000)
  # 262 = rows in docs/scairm/baltic_ir/ir_Central.csv (independent Python run)
  expect_equal(sum(!is.na(ch$impact_risk)), 262L)
  agg <- aggregate_scairm_ir(ch)
  expect_equal(agg$by_ec$ec[1], "Soft bottom deep")
  # The Python run clamped Hazard at 0.9999, i.e. Resistance 1e-4 for H = M = 1;
  # its top chain (anoxia -> soft bottom deep) was 0.9338895681792171.
  top <- compute_scairm_ir(read_scairm_workbook(path), resistance_floor = 1e-4)
  hit <- top[top$pressure %in% "Anoxia background" &
               top$ec %in% "Soft bottom deep" &
               top$activity %in% "Agriculture run-off overall derived effect", ]
  expect_equal(hit$impact_risk, 0.9338895681792171, tolerance = 1e-12)
})
