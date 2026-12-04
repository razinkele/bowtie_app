# Guided workflow test fixtures, shared by several test files.
# Moved from test-guided-workflow.R: testthat loads helper-*.R before any test
# file, so files that run earlier (test-guided-workflow-performance.R and
# test-guided-workflow-ui.R sort before it on Linux) can use them too.

# =============================================================================
# TEST DATA FIXTURES
# =============================================================================

# Create mock vocabulary data
create_mock_vocabulary <- function() {
  list(
    activities = data.frame(
      id = 1:10,
      name = c(
        "Agriculture",
        "Industrial discharge",
        "Urban development",
        "Commercial fishing",
        "Tourism activities",
        "Transportation",
        "Mining operations",
        "Forestry",
        "Aquaculture",
        "Waste disposal"
      ),
      category = c("Primary", "Secondary", "Tertiary", "Primary", "Tertiary",
                   "Secondary", "Primary", "Primary", "Primary", "Secondary"),
      stringsAsFactors = FALSE
    ),
    pressures = data.frame(
      id = 1:10,
      name = c(
        "Nutrient pollution",
        "Chemical contamination",
        "Habitat destruction",
        "Overfishing",
        "Physical disturbance",
        "Noise pollution",
        "Sediment runoff",
        "Temperature changes",
        "Plastic pollution",
        "Oil spills"
      ),
      category = c("Chemical", "Chemical", "Physical", "Biological", "Physical",
                   "Physical", "Physical", "Physical", "Chemical", "Chemical"),
      stringsAsFactors = FALSE
    ),
    controls = data.frame(
      id = 1:8,
      name = c(
        "Environmental regulations",
        "Impact assessments",
        "Protected areas",
        "Fishing quotas",
        "Pollution monitoring",
        "Treatment facilities",
        "Buffer zones",
        "Education programs"
      ),
      type = c("Regulatory", "Administrative", "Physical", "Regulatory",
               "Monitoring", "Technical", "Physical", "Social"),
      stringsAsFactors = FALSE
    ),
    consequences = data.frame(
      id = 1:6,
      name = c(
        "Biodiversity loss",
        "Ecosystem collapse",
        "Water quality degradation",
        "Human health impacts",
        "Economic losses",
        "Social impacts"
      ),
      severity = c("High", "Critical", "High", "High", "Medium", "Medium"),
      stringsAsFactors = FALSE
    )
  )
}

# Create test workflow state
create_test_workflow_state <- function() {
  list(
    current_step = 1,
    total_steps = 9,
    completed_steps = integer(0),
    progress_percentage = 0,
    project_name = "",
    central_problem = "",
    project_data = list(
      project_name = "",
      project_location = "",
      project_type = "",
      project_description = "",
      problem_statement = "",
      problem_category = "",
      problem_details = "",
      activities = list(),
      pressures = list(),
      preventive_controls = list(),
      consequences = list(),
      protective_controls = list(),
      escalation_factors = list()
    ),
    step_times = list()
  )
}

# Sample project scenarios for testing
create_test_scenarios <- function() {
  list(
    coastal_eutrophication = list(
      project_name = "Baltic Sea Eutrophication Management",
      project_location = "Baltic Sea, Northern Europe",
      project_type = "Marine",
      project_description = "Managing nutrient pollution and algal blooms in the Baltic Sea",
      problem_statement = "Excessive nutrient loading causing harmful algal blooms",
      problem_category = "Water Quality",
      problem_details = "High nitrogen and phosphorus levels from agricultural runoff",
      problem_scale = "Regional",
      problem_urgency = "High",
      activities = c("Agriculture", "Urban development", "Industrial discharge"),
      pressures = c("Nutrient pollution", "Chemical contamination", "Sediment runoff"),
      expected_controls = c("Environmental regulations", "Buffer zones", "Treatment facilities")
    ),
    
    coral_reef_degradation = list(
      project_name = "Great Barrier Reef Protection",
      project_location = "Great Barrier Reef, Australia",
      project_type = "Marine",
      project_description = "Protecting coral reefs from multiple stressors",
      problem_statement = "Coral bleaching and reef degradation",
      problem_category = "Ecosystem Health",
      problem_details = "Rising ocean temperatures and water quality issues",
      problem_scale = "Regional",
      problem_urgency = "Critical",
      activities = c("Tourism activities", "Commercial fishing", "Agriculture"),
      pressures = c("Temperature changes", "Physical disturbance", "Nutrient pollution"),
      expected_controls = c("Protected areas", "Fishing quotas", "Impact assessments")
    ),
    
    industrial_pollution = list(
      project_name = "Urban Industrial Pollution Control",
      project_location = "Industrial River Basin",
      project_type = "Freshwater",
      project_description = "Reducing industrial pollution in urban waterways",
      problem_statement = "Heavy metal contamination from industrial discharge",
      problem_category = "Pollution",
      problem_details = "Multiple industrial sources contributing to water contamination",
      problem_scale = "Local",
      problem_urgency = "High",
      activities = c("Industrial discharge", "Mining operations", "Waste disposal"),
      pressures = c("Chemical contamination", "Oil spills", "Plastic pollution"),
      expected_controls = c("Environmental regulations", "Treatment facilities", "Pollution monitoring")
    )
  )
}
