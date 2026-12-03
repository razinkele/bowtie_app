# =============================================================================
# scairm_workbook.R — read, validate and compute SCAIRM scoring workbooks
#
# Standalone (no Shiny, no app logging): loadable under bare Rscript.
# Method: Piet et al. (2023) "SCAIRM: a spatial cumulative assessment of
# impact risk for management", Ecological Indicators 157, 111157,
# doi:10.1016/j.ecolind.2023.111157.
#
# Per impact chain (activity -> pressure -> ecosystem component):
#   Exposure   = E + D - E*D
#   Resistance = (1 - H*M*B)^F        (continuous interaction: B = F = 1)
#   r_d        = ln(1 / Resistance)    depletion rate
#   r_r        = ln(50) / resilience   recovery rate (resilience in years)
#   EP         = r_d / (r_r + r_d)     effect potential (1 when Resistance = 0)
#   IR         = Exposure * EP         impact risk
# Aggregation (SM3): sum IR within pressure x component, cap at 1,
# combine across pressures as 1 - prod(1 - x), then mean across components.
#
# Workbook conventions (Baltic templates): Extent, Dispersal, Hazard and
# Magnitude are stored as percentages; Behaviour as a fraction; Resilience
# in years; Frequency as a number, or the text "NA" for a continuous
# interaction.
# =============================================================================

# Allowed values per parameter, in fraction units (Resilience in years).
SCAIRM_SCALES <- list(
  extent           = c(0, 0.01, 0.03, 0.37, 0.67, 1),
  dispersal        = c(0, 0.05, 0.15),
  hazard           = c(0.0001, 0.001, 0.01, 0.1, 1),
  magnitude        = c(0.001, 0.01, 0.1, 0.5, 1),
  behaviour        = c(0.005, 0.05, 0.5, 1),
  resilience_years = c(1, 6, 55, 100)
)

SCAIRM_SCORE_FIELDS <- c("extent", "dispersal", "frequency", "hazard",
                         "magnitude", "behaviour", "resilience_years")

# Workbook header (lower-cased, trimmed) -> chain-table column.
SCAIRM_HEADER_MAP <- c(
  "activity" = "activity", "pressure" = "pressure",
  "ec group" = "ec_group", "ec" = "ec",
  "extent" = "extent", "dispersal" = "dispersal", "frequency" = "frequency",
  "hazard" = "hazard", "magnitude" = "magnitude",
  "behaviour" = "behaviour", "behavior" = "behaviour",
  "resilience" = "resilience_years"
)

.scairm_issue <- function(basin = character(), row = integer(),
                          field = character(), value = character(),
                          severity = character(), issue = character()) {
  data.frame(basin = basin, row = as.integer(row), field = field,
             value = as.character(value), severity = severity, issue = issue,
             stringsAsFactors = FALSE)
}

.scairm_on_scale <- function(x, scale) {
  vapply(x, function(v) is.na(v) || any(abs(v - scale) <= 1e-9), logical(1))
}

#' Read the cleaned scoring sheet of a SCAIRM workbook into a chain table.
#'
#' @param path xlsx file.
#' @param sheet sheet name; default: the sheet named "Scoring_cleaned"
#'   (any case, space or underscore).
#' @param basin label stored in the `basin` column (default: file name).
#' @param hazard_units "percent" (default: value / 100), "fraction" (as is),
#'   or "mixed" (values <= 1 are fractions, larger values percentages).
#' @return data.frame, one row per chain, values in fraction units, with
#'   attribute "read_issues" (cells that are not numbers).
read_scairm_workbook <- function(path, sheet = NULL, basin = NULL,
                                 hazard_units = c("percent", "fraction", "mixed")) {
  hazard_units <- match.arg(hazard_units)
  if (is.null(basin)) basin <- tools::file_path_sans_ext(basename(path))
  if (is.null(sheet)) {
    sheets <- readxl::excel_sheets(path)
    sheet <- grep("^scoring[ _]?cleaned$", trimws(sheets),
                  ignore.case = TRUE, value = TRUE)
    if (length(sheet) == 0) {
      stop("No cleaned scoring sheet ('Scoring_cleaned') in ", basename(path),
           "; pass sheet = one of: ", paste(sheets, collapse = ", "))
    }
    sheet <- sheet[1]
  }
  raw <- suppressMessages(readxl::read_excel(path, sheet = sheet,
                                             col_types = "text",
                                             .name_repair = "minimal"))
  hdr <- tolower(trimws(names(raw)))
  n <- nrow(raw)
  # Some sheets ("scoring", "Copy of scoring") leave the activity header blank.
  if (!"activity" %in% hdr && length(hdr) && (is.na(hdr[1]) || hdr[1] == "")) {
    hdr[1] <- "activity"
  }
  needed <- c("pressure", "ec", SCAIRM_SCORE_FIELDS)
  missing <- needed[!needed %in% unname(SCAIRM_HEADER_MAP[hdr[hdr %in% names(SCAIRM_HEADER_MAP)]])]
  if (length(missing)) {
    stop("Sheet '", sheet, "' is not a SCAIRM scoring sheet: missing columns ",
         paste(missing, collapse = ", "), call. = FALSE)
  }
  get_col <- function(target) {
    idx <- which(hdr %in% names(SCAIRM_HEADER_MAP)[SCAIRM_HEADER_MAP == target])
    if (length(idx) == 0) return(rep(NA_character_, n))
    trimws(as.character(raw[[idx[1]]]))
  }

  out <- data.frame(basin = rep(basin, n), source_sheet = rep(sheet, n),
                    row = seq_len(n) + 1L, stringsAsFactors = FALSE)
  for (f in c("activity", "pressure", "ec_group", "ec")) out[[f]] <- get_col(f)

  issues <- list()
  freq_source <- rep("blank", n)
  for (f in SCAIRM_SCORE_FIELDS) {
    txt <- get_col(f)
    txt[!is.na(txt) & txt == ""] <- NA
    na_text <- !is.na(txt) & toupper(txt) == "NA"
    if (f == "frequency") freq_source[na_text] <- "NA text"
    txt[na_text] <- NA
    val <- suppressWarnings(as.numeric(txt))
    bad <- !is.na(txt) & is.na(val)
    if (any(bad)) {
      issues[[length(issues) + 1]] <- .scairm_issue(
        basin, out$row[bad], f, txt[bad], "error",
        "not a number; treated as missing")
    }
    if (f == "frequency") freq_source[!is.na(val)] <- "number"
    if (f == "frequency") freq_source[bad] <- "invalid"
    val <- switch(f,
      extent = , dispersal = , magnitude = val / 100,
      hazard = switch(hazard_units,
                      percent = val / 100,
                      fraction = val,
                      mixed = ifelse(val > 1, val / 100, val)),
      val)
    out[[f]] <- val
  }
  out$frequency_source <- freq_source
  out$mechanism <- ifelse(freq_source == "invalid", NA_character_,
                          ifelse(is.na(out$frequency), "continuous",
                                 "intermittent"))

  keep <- !(is.na(out$activity) & is.na(out$pressure) & is.na(out$ec))
  out <- out[keep, , drop = FALSE]
  rownames(out) <- NULL
  iss <- if (length(issues)) do.call(rbind, issues) else .scairm_issue()
  attr(out, "read_issues") <- iss[iss$row %in% out$row, , drop = FALSE]
  out
}

.scairm_required_present <- function(chains) {
  base_ok <- !is.na(chains$extent) & !is.na(chains$dispersal) &
    !is.na(chains$hazard) & !is.na(chains$magnitude) &
    !is.na(chains$resilience_years) & !is.na(chains$mechanism)
  inter_ok <- chains$mechanism %in% "continuous" |
    (!is.na(chains$frequency) & !is.na(chains$behaviour))
  base_ok & inter_ok
}

#' Validate a chain table from read_scairm_workbook().
#'
#' @return data.frame of issues (basin, row, field, value, severity, issue);
#'   severity is "error" (wrong data), "warning" (suspicious) or "info"
#'   (incomplete scoring). Row is the spreadsheet row (NA for issues that
#'   span several rows).
validate_scairm_chains <- function(chains) {
  out <- list(attr(chains, "read_issues"))
  add <- function(...) out[[length(out) + 1]] <<- .scairm_issue(...)

  for (f in names(SCAIRM_SCALES)) {
    off <- !.scairm_on_scale(chains[[f]], SCAIRM_SCALES[[f]])
    if (any(off)) {
      add(chains$basin[off], chains$row[off], f, signif(chains[[f]][off], 6),
          "error", paste0("off the SCAIRM scale (allowed: ",
                          paste(SCAIRM_SCALES[[f]], collapse = ", "), ")"))
    }
  }

  fr <- chains$frequency
  neg <- !is.na(fr) & fr < 0
  if (any(neg)) add(chains$basin[neg], chains$row[neg], "frequency", fr[neg],
                    "error", "negative frequency")
  zero <- !is.na(fr) & fr == 0
  if (any(zero)) add(chains$basin[zero], chains$row[zero], "frequency", 0,
                     "warning", "frequency 0 makes impact risk 0")

  complete <- .scairm_required_present(chains)
  blank_f <- complete & chains$frequency_source == "blank"
  if (any(blank_f)) add(chains$basin[blank_f], chains$row[blank_f], "frequency",
                        "", "warning",
                        "frequency blank; treated as continuous (write NA if intended)")

  started <- !is.na(chains$hazard) | !is.na(chains$magnitude) |
    !is.na(chains$behaviour) | !is.na(chains$resilience_years)
  required <- c("extent", "dispersal", "hazard", "magnitude", "resilience_years")
  read_iss <- attr(chains, "read_issues")
  for (f in c(required, "behaviour")) {
    already <- chains$row %in% read_iss$row[read_iss$field == f]
    miss <- started & is.na(chains[[f]]) & !already
    if (f == "behaviour") miss <- miss & chains$mechanism %in% "intermittent"
    if (any(miss)) add(chains$basin[miss], chains$row[miss], f, "", "info",
                       "missing; impact risk not computed")
  }

  labelled <- !is.na(chains$activity) & !is.na(chains$pressure) & !is.na(chains$ec)
  for (f in c("activity", "pressure", "ec")) {
    for (b in unique(chains$basin)) {
      n_blank <- sum(is.na(chains[[f]]) & chains$basin == b)
      if (n_blank > 0) add(b, NA_integer_, f, paste(n_blank, "rows"), "warning",
                           "label blank; these rows are not checked for duplicates")
    }
  }

  key <- paste(chains$basin, chains$activity, chains$pressure, chains$ec,
               sep = "\r")
  key[!labelled] <- NA
  scores <- do.call(paste, c(lapply(SCAIRM_SCORE_FIELDS,
                                    function(f) format(chains[[f]], digits = 12)),
                             sep = "|"))
  for (k in unique(key[duplicated(key) & !is.na(key)])) {
    idx <- which(key == k)
    if (length(unique(scores[idx])) > 1) {
      add(chains$basin[idx[1]], chains$row[idx[1]], "chain",
          paste0(paste(chains$activity[idx[1]], chains$pressure[idx[1]],
                       chains$ec[idx[1]], sep = " / "),
                 " (rows ", paste(chains$row[idx], collapse = ", "), ")"),
          "error", "duplicate chain with conflicting scores")
    }
  }

  has_res <- !is.na(chains$resilience_years) & !is.na(chains$ec)
  if (any(has_res)) {
    by_ec <- split(chains$resilience_years[has_res],
                   paste(chains$basin[has_res], chains$ec[has_res], sep = "\r"))
    for (k in names(by_ec)) {
      vals <- sort(unique(by_ec[[k]]))
      if (length(vals) > 1) {
        parts <- strsplit(k, "\r", fixed = TRUE)[[1]]
        add(parts[1], NA_integer_, "resilience_years",
            paste0(parts[2], ": ", paste(vals, collapse = ", ")), "warning",
            "component has several resilience values; the paper uses one per component")
      }
    }
  }

  res <- do.call(rbind, out)
  sev_rank <- match(res$severity, c("error", "warning", "info"))
  res <- res[order(sev_rank, res$basin, res$row, res$field), , drop = FALSE]
  rownames(res) <- NULL
  res
}

#' Count validation issues by severity, field and issue text.
#'
#' @param issues output of validate_scairm_chains().
#' @return data.frame(severity, field, issue, count): errors first, then
#'   warnings, then info; within each, the most frequent first.
summarise_scairm_issues <- function(issues) {
  if (nrow(issues) == 0) {
    return(data.frame(severity = character(), field = character(),
                      issue = character(), count = integer(),
                      stringsAsFactors = FALSE))
  }
  key <- paste(issues$severity, issues$field, issues$issue, sep = "\r")
  first <- !duplicated(key)
  out <- data.frame(severity = issues$severity[first],
                    field = issues$field[first],
                    issue = issues$issue[first],
                    count = as.integer(table(key)[key[first]]),
                    stringsAsFactors = FALSE)
  out <- out[order(match(out$severity, c("error", "warning", "info")),
                   -out$count), , drop = FALSE]
  rownames(out) <- NULL
  out
}

#' Compute exposure, effect potential and impact risk per chain.
#'
#' @param chains chain table (fraction units).
#' @param resistance_floor lower bound on Resistance; 0 (default) follows the
#'   paper, where Resistance 0 gives effect potential 1. A small positive
#'   floor reproduces tools that clamp Hazard below 1.
#' @return chains with exposure, resistance, depletion_rate, recovery_rate,
#'   effect_potential, impact_risk (NA where an input is missing).
compute_scairm_ir <- function(chains, resistance_floor = 0) {
  cont <- chains$mechanism %in% "continuous"
  b <- ifelse(cont, 1, chains$behaviour)
  f <- ifelse(cont, 1, chains$frequency)
  ok <- .scairm_required_present(chains) & chains$resilience_years > 0
  ok[is.na(ok)] <- FALSE

  exposure <- chains$extent + chains$dispersal - chains$extent * chains$dispersal
  resistance <- pmax((1 - chains$hazard * chains$magnitude * b)^f,
                     resistance_floor)
  rd <- -log(resistance)
  rr <- log(50) / chains$resilience_years
  ep <- ifelse(is.infinite(rd), 1, rd / (rr + rd))

  na_out <- function(x) ifelse(ok, x, NA_real_)
  chains$exposure <- na_out(exposure)
  chains$resistance <- na_out(resistance)
  chains$depletion_rate <- na_out(rd)
  chains$recovery_rate <- na_out(rr)
  chains$effect_potential <- na_out(ep)
  chains$impact_risk <- na_out(exposure * ep)
  chains
}

#' Aggregate chain impact risk per ecosystem component (SM3).
#'
#' @param chains output of compute_scairm_ir().
#' @param cap_pressure_sum cap each pressure x component sum at 1 before
#'   combining (default TRUE; without it 1 - prod(1 - x) can go negative).
#' @return list(by_pressure_ec, by_ec, ecosystem_mean); by_ec sorted with
#'   the highest impact risk first.
aggregate_scairm_ir <- function(chains, cap_pressure_sum = TRUE) {
  d <- chains[!is.na(chains$impact_risk), , drop = FALSE]
  empty_pe <- data.frame(basin = character(), ec = character(),
                         pressure = character(), impact_risk_sum = numeric(),
                         n_chains = integer(), stringsAsFactors = FALSE)
  empty_ec <- data.frame(basin = character(), ec = character(),
                         impact_risk = numeric(), n_pressures = integer(),
                         stringsAsFactors = FALSE)
  if (nrow(d) == 0) {
    return(list(by_pressure_ec = empty_pe, by_ec = empty_ec,
                ecosystem_mean = NA_real_))
  }

  pe_key <- paste(d$basin, d$ec, d$pressure, sep = "\r")
  pe_idx <- split(seq_len(nrow(d)), pe_key)
  by_pe <- do.call(rbind, lapply(pe_idx, function(i) {
    data.frame(basin = d$basin[i[1]], ec = d$ec[i[1]],
               pressure = d$pressure[i[1]],
               impact_risk_sum = sum(d$impact_risk[i]),
               n_chains = length(i), stringsAsFactors = FALSE)
  }))
  rownames(by_pe) <- NULL

  x <- by_pe$impact_risk_sum
  if (cap_pressure_sum) x <- pmin(x, 1)
  ec_idx <- split(seq_len(nrow(by_pe)), paste(by_pe$basin, by_pe$ec, sep = "\r"))
  by_ec <- do.call(rbind, lapply(ec_idx, function(i) {
    data.frame(basin = by_pe$basin[i[1]], ec = by_pe$ec[i[1]],
               impact_risk = 1 - prod(1 - x[i]),
               n_pressures = length(i), stringsAsFactors = FALSE)
  }))
  by_ec <- by_ec[order(-by_ec$impact_risk, by_ec$ec), , drop = FALSE]
  rownames(by_ec) <- NULL

  list(by_pressure_ec = by_pe, by_ec = by_ec,
       ecosystem_mean = mean(by_ec$impact_risk))
}
