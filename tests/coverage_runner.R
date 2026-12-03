# =============================================================================
# Code Coverage Runner
# =============================================================================
# File: tests/coverage_runner.R
# Purpose: Generate code coverage reports using covr
# =============================================================================

cat("========================================\n")
cat("Code Coverage Analysis\n")
cat("========================================\n\n")

# Check if covr is available
if (!requireNamespace("covr", quietly = TRUE)) {
  cat("Installing covr package...\n")
  install.packages("covr", repos = "https://cloud.r-project.org")
}

library(covr)

# Set working directory
if (basename(getwd()) == "tests") {
  setwd("..")
}

cat("Working directory:", getwd(), "\n\n")

# Define source files to measure coverage for
source_files <- c(
  # Core files
  "utils.R",
  "vocabulary.R"
)

# Add server modules if directory exists
if (dir.exists("server_modules")) {
  source_files <- c(
    source_files,
    list.files("server_modules", pattern = "\\.R$", full.names = TRUE)
  )
} else {
  cat("Warning: server_modules directory not found\n")
}

# Filter to existing files
source_files <- source_files[file.exists(source_files)]

# Validate source files not empty
if (length(source_files) == 0) {
  cat("ERROR: No source files found\n")
  quit(status = 1)
}

cat("Measuring coverage for", length(source_files), "source files:\n")
for (f in source_files) {
  cat("  -", f, "\n")
}

# The measured files call log_debug()/bowtie_log() and use constants when they
# load, so load configuration, logging and helpers first. global.R is not
# sourced: it would load the measured files too, outside covr's tracing.
for (f in c("config.R", "constants.R", "config/logging.R",
            "helpers/error_handling.R", "helpers/security_helpers.R")) {
  if (file.exists(f)) sys.source(f, envir = globalenv())
}

# covr sources each test file into its tracing environment. Instead of
# sourcing test files one by one (no helpers, and a top-level error in one
# file would abort the whole run), use a single driver that runs the testthat
# suite as CI does, with the tracing environment as the parent of each test
# file's environment so the tests call the traced functions.
n_tests <- length(list.files("tests/testthat", pattern = "^test-.*\\.R$"))
driver <- tempfile("coverage_driver_", fileext = ".R")
writeLines(c(
  "testthat::test_dir('tests/testthat', env = environment(),",
  "  reporter = testthat::CheckReporter$new(), stop_on_failure = FALSE)"
), driver)

cat("\nRunning", n_tests, "test files through testthat\n\n")

# Run coverage analysis
cat("Running coverage analysis (this may take a few minutes)...\n\n")

coverage <- tryCatch({
  covr::file_coverage(
    source_files = source_files,
    test_files = driver
  )
}, error = function(e) {
  cat("Error running coverage:", e$message, "\n")
  NULL
})

if (!is.null(coverage)) {
  # Print summary
  cat("\n========================================\n")
  cat("COVERAGE SUMMARY\n")
  cat("========================================\n")

  print(coverage)

  # Calculate overall percentage
  coverage_df <- as.data.frame(coverage)
  if (nrow(coverage_df) > 0) {
    total_lines <- sum(coverage_df$value >= 0, na.rm = TRUE)
    covered_lines <- sum(coverage_df$value > 0, na.rm = TRUE)

    # Guard clause for division by zero
    if (total_lines > 0) {
      percentage <- round(covered_lines / total_lines * 100, 1)
    } else {
      percentage <- 0
    }

    cat("\n----------------------------------------\n")
    cat(sprintf("Overall Coverage: %.1f%% (%d/%d lines)\n",
                percentage, covered_lines, total_lines))
    cat("----------------------------------------\n")

    # Target check
    if (percentage >= 60) {
      cat("\n✅ Coverage meets 60% target!\n")
    } else {
      cat(sprintf("\n⚠️  Coverage below 60%% target (need %.1f%% more)\n",
                  60 - percentage))
    }
  }

  # Generate HTML report
  report_path <- "tests/coverage_report.html"
  cat("\nGenerating HTML report:", report_path, "\n")

  tryCatch({
    covr::report(coverage, file = report_path, browse = FALSE)
    cat("✅ HTML report generated successfully\n")
  }, error = function(e) {
    cat("Warning: Could not generate HTML report:", e$message, "\n")
  })

  # Generate Cobertura XML for CI/CD
  xml_path <- "tests/coverage.xml"
  cat("Generating Cobertura XML:", xml_path, "\n")

  tryCatch({
    covr::to_cobertura(coverage, filename = xml_path)
    cat("✅ Cobertura XML generated successfully\n")
  }, error = function(e) {
    cat("Warning: Could not generate Cobertura XML:", e$message, "\n")
  })

} else {
  cat("\n❌ Coverage analysis failed\n")
  quit(status = 1)
}

cat("\n========================================\n")
cat("Coverage analysis complete\n")
cat("========================================\n")
