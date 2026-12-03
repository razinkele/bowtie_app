# =============================================================================
# scairm_workbook_cli.R — validate a SCAIRM scoring workbook and compute
# impact risk from the command line.
#
# Usage:
#   Rscript scairm_workbook_cli.R <workbook.xlsx> <output_dir>
#           [--basin=NAME] [--sheet=NAME] [--hazard-units=percent|fraction|mixed]
#           [--resistance-floor=0]
#
# Writes to <output_dir>:
#   <basin>_issues.csv      validation issues (error / warning / info)
#   <basin>_chains_ir.csv   computed chains, highest impact risk first
#   <basin>_ec_ranking.csv  impact risk per ecosystem component (SM3)
# and prints a short summary.
# =============================================================================

local({
  args <- commandArgs(trailingOnly = TRUE)
  opts <- grep("^--", args, value = TRUE)
  pos <- setdiff(args, opts)
  if (length(pos) != 2) {
    stop("usage: Rscript scairm_workbook_cli.R <workbook.xlsx> <output_dir> ",
         "[--basin=NAME] [--sheet=NAME] [--hazard-units=percent|fraction|mixed] ",
         "[--resistance-floor=0]", call. = FALSE)
  }
  opt <- function(name, default = NULL) {
    hit <- grep(paste0("^--", name, "="), opts, value = TRUE)
    if (length(hit)) sub(paste0("^--", name, "="), "", hit[1]) else default
  }

  script_dir <- dirname(normalizePath(sub("^--file=", "",
    grep("^--file=", commandArgs(FALSE), value = TRUE)[1])))
  source(file.path(script_dir, "scairm_workbook.R"), local = TRUE)

  path <- pos[1]
  out_dir <- pos[2]
  dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

  chains <- read_scairm_workbook(path, sheet = opt("sheet"), basin = opt("basin"),
                                 hazard_units = opt("hazard-units", "percent"))
  basin <- chains$basin[1]
  issues <- validate_scairm_chains(chains)
  ir <- compute_scairm_ir(chains, resistance_floor =
                            as.numeric(opt("resistance-floor", "0")))
  agg <- aggregate_scairm_ir(ir)

  stem <- gsub("[^A-Za-z0-9_-]+", "_", basin)
  scored <- ir[!is.na(ir$impact_risk), , drop = FALSE]
  scored <- scored[order(-scored$impact_risk), , drop = FALSE]
  utils::write.csv(issues, file.path(out_dir, paste0(stem, "_issues.csv")),
                   row.names = FALSE, na = "")
  utils::write.csv(scored, file.path(out_dir, paste0(stem, "_chains_ir.csv")),
                   row.names = FALSE, na = "")
  utils::write.csv(agg$by_ec, file.path(out_dir, paste0(stem, "_ec_ranking.csv")),
                   row.names = FALSE, na = "")

  cat(sprintf("%s  [%s]\n", basin, chains$source_sheet[1]))
  cat(sprintf("  chains: %d   impact risk computed: %d\n",
              nrow(chains), nrow(scored)))
  sev <- table(factor(issues$severity, c("error", "warning", "info")))
  cat(sprintf("  issues: %d error, %d warning, %d info\n",
              sev[["error"]], sev[["warning"]], sev[["info"]]))
  top <- summarise_scairm_issues(issues)
  for (i in seq_len(min(8, nrow(top)))) {
    cat(sprintf("    %-7s %-16s x%-5d %s\n", top$severity[i], top$field[i],
                top$count[i], substr(top$issue[i], 1, 70)))
  }
  if (nrow(agg$by_ec)) {
    cat(sprintf("  ecosystem mean impact risk: %.3f over %d components\n",
                agg$ecosystem_mean, nrow(agg$by_ec)))
    for (i in seq_len(min(5, nrow(agg$by_ec)))) {
      cat(sprintf("    %-32s %.3f (%d pressures)\n", agg$by_ec$ec[i],
                  agg$by_ec$impact_risk[i], agg$by_ec$n_pressures[i]))
    }
  }
  cat(sprintf("  written to %s\n", normalizePath(out_dir)))
})
