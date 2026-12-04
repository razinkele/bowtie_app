# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Application Overview

This is an R Shiny web application for Environmental Bowtie Risk Analysis with Bayesian Network integration. The application enables environmental risk assessment using bowtie diagrams enhanced with probabilistic modeling through Bayesian networks.

**Version**: 5.7.0 (Scientific Foundations Edition)
**Release Date**: March 2026
**Framework Updates**: Scientific causal knowledge base with 301 peer-reviewed connections, ODEMM risk scoring, recovery time estimates, Bayesian network topology redesign, and comprehensive code quality fixes. Built on v5.6.0 testing infrastructure.

## Running the Application

The application supports two launcher methods:

### Method 1: Standard Launcher (app.R)
```r
# In R console or RStudio
Rscript app.R
# Local access only, suitable for development
# Automatically sources global.R, ui.R, server.R
```

### Method 2: Network-Ready Launcher (start_app.R) - Recommended
```r
# Use the optimized start script for network access
Rscript start_app.R
# Reads configuration from config.R (port 3838, host 0.0.0.0)
# App will be accessible across your network
```

### Access Links
- **Local machine**: http://localhost:3838
- **Network access**: http://[YOUR_IP]:3838 (replace [YOUR_IP] with actual IP address)
- Both launchers now use port 3838 by default (configured in config.R)

The application requires these R packages to be installed:
- shiny, bslib, DT, readxl, openxlsx
- ggplot2, plotly, dplyr, visNetwork
- shinycssloaders, colourpicker, htmlwidgets, shinyjs
- bnlearn, gRain, igraph, DiagrammeR (for Bayesian networks)

Missing packages are automatically installed when the application starts.

## Core Architecture

The application follows a modular Shiny architecture with separate files for different concerns:

### `app.R` (Standard Application Launcher)
- Standard Shiny application launcher (local development)
- Sources global.R, ui.R, and server.R files
- Entry point: `shinyApp(ui = ui, server = server)` near the end of `app.R` (line ~69, inside `if (interactive())`).
- Suitable for RStudio "Run App" button and local development

### `start_app.R` (Network-Ready Launcher)
- Enhanced launcher for network deployment
- Reads configuration from config.R for host/port settings
- Default: port 3838, host 0.0.0.0 (network access enabled)
- Displays connection URLs and current IP address

### `global.R` (Global Configuration)
- Package loading and dependency management
- Vocabulary data initialization and error handling
- Sources all utility and workflow modules
- Enhanced package loading with BiocManager support

### `ui.R` (User Interface Definition)
- Complete Shiny UI definition with Bootstrap 5 themes
- All tabbed interface layouts and input components
- Environmental scenario selectors and form elements
- FontAwesome icon integration and responsive design

### `server.R` (Server Logic)
- Complete Shiny server function with all reactive logic
- Data processing, visualization, and export functionality
- Session management and user interaction handlers
- Integration with Bayesian networks and guided workflow

### `utils.R` (Utility Functions)
- Environmental data generation and processing functions
- Sample data creation for bowtie analysis
- Data manipulation and formatting utilities
- Caching mechanisms for performance optimization

### `vocabulary.R` (Data Management)
- Hierarchical data reading from Excel files
- Functions for loading activities, pressures, consequences, and controls
- Data structure management for bowtie components

### `bowtie_bayesian_network.R` (Bayesian Network Integration)
- Converts bowtie diagrams to Bayesian network structures
- Probabilistic risk modeling and inference
- Network visualization and analysis functions

**Bayesian Network Topology (v5.7.0)**: Uses proper bowtie fan-in/fan-out structure where Activities→Pressures converge on the Central Problem, which then fans out to Consequences. Controls and Mitigations connect as barriers on their respective sides.

### `vocabulary_bowtie_generator.R` (Vocabulary-Based Network Generator)
- Generates bow-tie networks using vocabulary elements from Excel files
- AI-powered intelligent linking between vocabulary components
- Creates Excel output compatible with main application
- Supports multiple central problems and configurable parameters

### `causal_knowledge_base.R` (Scientific Knowledge Base)
- 301 peer-reviewed causal connections (MSFD/DPSIR framework)
- Activity→Pressure (106), Pressure→Consequence (62), Control→Pressure (133)
- ODEMM risk scoring: spatial_extent, frequency, persistence, severity (1-5)
- Recovery time estimates: recovery_years_min/max, reversibility
- 16 cited references with DOIs and URLs
- Lookup functions: find_kb_connections(), get_kb_references(), calculate_odemm_risk()

### `guided_workflow.R` (Guided Workflow System)
- Step-by-step wizard for creating bowtie diagrams
- 8-step guided process with vocabulary integration
- Interactive workflow with progress tracking
- Server-side handlers for all user interactions

### `feedback_storage.R` + `feedback_status_cli.R` (Feedback Status Tracking)
- Pure-R, Shiny-free storage layer over the per-item JSON files in `data/feedback/`. Loadable standalone under bare `Rscript` (defines its own `%||%`, resolves the app root via `feedback_root()`, namespaced `jsonlite`, no `log_*()`).
- Functions: `list_feedback(status=NULL)` (flat data.frame, 14-column contract), `read_feedback(id)` (full record incl. `resolution_log`), `update_feedback_status(id, new_status, note, resolved_by, version)` → `list(success, message, record)`. Statuses: `open → in_progress → resolved` (+ `wont_fix`, `duplicate`); valid set in `VALID_FEEDBACK_STATUSES`. Atomic same-dir-temp + checked `file.rename` write; id validated against `FEEDBACK_ID_PATTERN`.
- `feedback_status_cli.R` is an argv wrapper (note passed via a temp file, never `Rscript -e` interpolation) used by the **`resolve-feedback`** project skill (`.claude/skills/resolve-feedback/`) to triage and mark items.
- Shiny side (`server_modules/feedback_module.R`): `load_all_feedback()` delegates to `list_feedback()`. The "All Feedback" table + status panel are **viewable by all users**, but **marking is admin-only** (`is_feedback_admin()`), and submitter Email + internal resolution columns are hidden from non-admins. Submitters see a status badge on their own items (ids tracked in browser `localStorage`).


## Data Structure

The application works with Excel files containing hierarchical environmental data:
- **Activities**: Human activities that create environmental pressures
- **Pressures**: Environmental stressors resulting from activities  
- **Consequences**: Environmental impacts from pressures
- **Controls**: Mitigation measures and protective controls

Key data files:
- `CAUSES.xlsx`, `CONSEQUENCES.xlsx`, `CONTROLS.xlsx`: Structured vocabulary data
- `environmental_bowtie_data_2025-06-19.xlsx`: Main dataset

## Key Features

1. **Interactive Bowtie Diagram Creation**: Visual risk assessment tool
2. **Guided Workflow System**: 8-step wizard for creating bowtie diagrams with vocabulary integration
3. **Bayesian Network Analysis**: Probabilistic modeling of environmental risks
4. **Data Import/Export**: Excel file handling for risk data
5. **Vocabulary Management**: Hierarchical categorization of environmental factors
6. **Risk Visualization**: Interactive charts and network diagrams

## Guided Workflow System

The application features a comprehensive 8-step guided workflow for creating bowtie diagrams:

### Workflow Steps:
1. **📋 Project Setup**: Basic project information and configuration
2. **🎯 Central Problem Definition**: Define the core environmental problem
3. **⚠️ Threats & Causes**: Select activities and pressures from vocabulary (53 activities, 36 pressures)
4. **🛡️ Preventive Controls**: Choose mitigation measures from 74 available controls
5. **💥 Consequences**: Identify potential impacts from 26 consequence categories
6. **🚨 Protective Controls**: Add protective measures and recovery controls
7. **✅ Review & Validate**: Validate connections and review complete bowtie
8. **🎉 Finalize & Export**: Export completed analysis to Excel

### Key Improvements (Latest Version):
- **Vocabulary Integration**: All search widgets use real environmental vocabulary data
- **Empty Search Widgets**: SelectizeInput widgets start empty for immediate typing
- **Full Server Functionality**: All "Add" buttons work with visual table feedback
- **Activity-Pressure Linkage**: Dynamic connection tables showing relationships
- **Consequence Management**: Complete vocabulary-based consequence selection
- **Duplicate Prevention**: Prevents adding the same item multiple times
- **Progress Tracking**: Visual progress indicators throughout the workflow

### Technical Features:
- **Real-time Search**: Type-ahead search through 189+ vocabulary items
- **Server-side Validation**: Input validation and error handling
- **Reactive UI**: Dynamic updates based on user selections
- **Data Persistence**: Maintains state across workflow steps
- **Export Integration**: Seamless export to Excel format compatible with main application

### Environmental Scenario Templates (Latest Update - December 2025)

The application now includes **16 comprehensive environmental scenario templates** organized by geographic region across multiple interfaces:

#### **Guided Workflow (Step 1) - Environmental Scenarios (Ordered):**

**General Marine Scenarios (6):**
1. 🌊 **Marine pollution from shipping & coastal activities** - Comprehensive maritime pollution assessment
2. 🏭 **Industrial contamination through chemical discharge** - Chemical pollutant risk analysis
3. 🚢 **Oil spills from maritime transportation** - Petroleum-based contamination scenarios
4. 🌾 **Agricultural runoff causing eutrophication** - Nutrient pollution and water quality impacts
5. 🐟 **Overfishing and commercial stock depletion** - Marine resource depletion and ecosystem impacts
6. 🐠 **Marine biodiversity loss and ecosystem degradation** - Species decline, habitat destruction, and ecosystem imbalance

**Martinique-Specific Scenarios (7):**
7. ⛰️ **Martinique: Coastal erosion and beach degradation** - Sea level rise and storm surge impacts
8. 🌿 **Martinique: Sargassum seaweed influx impacts** - Massive seaweed arrivals and ecosystem disruption
9. 🌊 **Martinique: Coral reef degradation and bleaching** - Caribbean reef ecosystem threats
10. 💧 **Martinique: Watershed pollution from agriculture** - Chlordecone legacy and nutrient runoff
11. 🌳 **Martinique: Mangrove forest degradation** - Coastal development and climate impacts
12. 🌪️ **Martinique: Hurricane and tropical storm impacts** - Extreme weather and ecosystem disruption
13. 🚢 **Martinique: Marine tourism environmental pressures** - Cruise ships and recreation impacts

**Scenario count:** 13 listed here (6 General + 7 Martinique). The active `environmental_scenarios.R` also defines `offshore_wind_biodiversity` (Nature-Inclusive Design), for **14 scenarios in production**. Earlier docs claimed "Macaronesian" scenarios — those were never shipped and have been removed from this list.

### UI/UX Enhancements (September 2025)

#### **FontAwesome Icon Integration Standardized:**
- ✅ **Standardized icon usage** - Consistent use of `icon()` function across all components
- ✅ **Removed circular dependencies** - Fixed import logic in guided workflow modules
- ✅ **Consistent icon display** - Uniform FontAwesome icon rendering across all interfaces
- ✅ **Theme compatibility** - Icons properly integrate with Bootstrap 5 Zephyr theme

#### **Environmental Scenario Updates:**
- ✅ **New overfishing scenario** - Added comprehensive marine resource depletion template
- ✅ **Fish emoji integration** - Used 🐟 emoji for visual consistency

- ✅ **Streamlined data interface** - Removed redundant scenarios from data upload page
- ✅ **Template positioning** - Optimized scenario selector placement in Step 1

#### **Data Generation Enhancements:**
- ✅ **Comprehensive vocabulary coverage** - Generated 357+ scenarios from complete vocabulary
- ✅ **Enhanced scenario coverage** - 53/53 activities, 36/36 pressures, 102/102 controls, 26/26 consequences
- ✅ **Realistic environmental modeling** - Multi-dimensional risk analysis across all vocabulary elements

## Critical Usability Fixes (Version 5.3.3 - December 2025)

The application received three critical usability improvements based on extensive user testing:

### Issue #1: Category Header Filtering ✅

**Problem**: Users could select category headers (Level 1 ALL CAPS items) which are meant only for organization.

**Solution**:
- Added filtering logic to all vocabulary selectors (activities, pressures, controls, consequences)
- Only Level 2+ items are now shown in dropdown lists
- Applied to 5 different selection widgets throughout the guided workflow

**Files Modified**:
- `guided_workflow.R` — vocabulary-selector observers in the step UIs (filtering applied at the `updateSelectizeInput` call sites; specific line numbers vary as the file is refactored).

**Impact**: Users can now only select actual items, eliminating confusion

### Issue #4: Delete Functionality ✅

**Problem**: No way to remove items once added to tables - users had to restart workflow to fix mistakes.

**Solution**:
- Added delete button column to all 6 data tables:
  - Activities table
  - Pressures table
  - Preventive controls table
  - Consequences table
  - Protective controls table
  - Escalation factors table
- Each delete button updates both reactive values and workflow state
- Clear visual indication with red trash icon buttons

**Files Modified**:
- `guided_workflow.R` (12 new observer functions, 6 updated table renderers)

**Impact**: Users can now easily correct mistakes without restarting

### Issue #11: Data Persistence Enhancement ✅

**Problem**: Data would disappear when navigating between steps or "playing around with the system".

**Solution**:
- Enhanced state validation in `save_step_data()` function
- Added data integrity checks to prevent NULL overwrites
- Comprehensive debugging logging to track data counts
- All data fields initialized to prevent accidental loss

**Files Modified**:
- `guided_workflow.R` and `guided_workflow_validation.R` (the `save_step_data()` function and surrounding state-validation; line numbers omitted — workflow logic is now split across 8 `guided_workflow_*.R` files).

**Impact**: Data now reliably persists across all navigation scenarios

### Documentation
- **CRITICAL_FIXES_v5.3.3.md**: Comprehensive documentation of all usability fixes
- **Testing**: All fixes manually tested and verified working

## Critical Fixes (Version 5.3.2 - December 2025)

The application received comprehensive fixes to resolve critical usability and stability issues in the guided workflow system:

### Workflow & Navigation Fixes

#### **IP Address Detection (Windows Compatibility)**
- **Fixed**: Application crash on startup with error `'length = 2' in coercion to 'logical(1)'`
- **Resolution**: Added cross-platform IP detection for Windows/Linux/Mac
- **File**: `start_app.R` lines 30-64
- **Result**: Application now starts successfully on all platforms

#### **Template Selection System**
- **Fixed**: All 14 environmental scenario templates now work correctly
- **Resolution**: Added comprehensive error handling and debugging
- **File**: `guided_workflow.R` — template-selection observer (`observeEvent(input$problem_template)`)
- **Result**: Templates populate Steps 1-2 automatically for all scenarios

#### **Server Disconnection Issues**
- **Fixed**: Server no longer disconnects during workflow navigation
- **Resolution**: Fixed undefined `current_lang` variable, added error handling
- **Files**: Multiple sections in `guided_workflow.R`
- **Result**: Smooth navigation through all 8 workflow steps

#### **Validation & Error Handling**
- **Fixed**: Missing required fields no longer cause crashes
- **Resolution**: NULL-safe input access, graceful error recovery
- **File**: `guided_workflow.R` and `guided_workflow_validation.R` — `validate_current_step()` and surrounding step-navigation observers
- **Result**: Clear validation messages instead of server crashes

### Export & Completion Fixes

#### **Complete Workflow Button**
- **Added**: Prominent "Complete Workflow" button in Step 8
- **Location**: Top of export options section (large green button)
- **File**: `guided_workflow.R` — Step 8 "Complete Workflow" button + handler
- **Result**: Users can now clearly finalize their workflow

#### **Auto-Complete on Export**
- **Improved**: Export functions now auto-complete workflow if needed
- **Affected**: Export to Excel, Generate PDF, Load to Main
- **Files**: `guided_workflow.R` and `guided_workflow_export.R` — Step 8 export observers (Excel / PDF / Load to Main)
- **Result**: Seamless export experience without confusing errors

#### **Load Progress Functionality**
- **Fixed**: Loading saved workflow files no longer causes errors
- **Resolution**: Removed undefined variable, added multi-format support
- **File**: `guided_workflow.R` and `guided_workflow_autosave.R` — workflow-state load/restore logic
- **Result**: Backward-compatible file loading with automatic data migration

### Documentation Added
- `WORKFLOW_FIXES_2025.md`: Complete documentation of navigation & template fixes
- `EXPORT_FIXES_2025.md`: Comprehensive export & completion fixes documentation
- `COMPLETE_FIXES_SUMMARY.md`: Master summary of all v5.3.2 improvements

### Testing Updates
- **New Test Suite**: `tests/testthat/test-workflow-fixes.R`
- **Coverage**: Templates, navigation, validation, export, load progress
- **Integration**: Added to comprehensive test runner v5.3.2

## Testing Framework (Version 5.3.2 Enhanced)

The application includes a state-of-the-art testing framework with comprehensive test coverage, performance regression detection, and CI/CD integration:

### Running Tests
```r
# Run all tests with enhanced reporting
Rscript tests/comprehensive_test_runner.R

# Quick test suite for core functionality
Rscript tests/test_runner.R

# Run specific test categories
source("tests/testthat/test-utils.R")
source("tests/testthat/test-vocabulary.R")
source("tests/testthat/test-bayesian-network.R")
```

### Advanced Test Structure (Version 5.3.2)
#### **Core Test Suites:**
- `tests/testthat/test-utils.R`: Core utility functions, data generation, validation with advanced edge cases
- `tests/testthat/test-vocabulary.R`: Vocabulary management and hierarchical data processing with performance benchmarks
- `tests/testthat/test-bayesian-network.R`: Bayesian network creation and inference with probabilistic validation
- `tests/testthat/test-shiny-app.R`: Integration tests for Shiny application components with UI/server validation
- `tests/testthat/test-vocabulary-bowtie-generator.R`: Vocabulary-based bow-tie generation with AI linking validation
- `tests/testthat/test-integration-workflow.R`: End-to-end integration tests with complete workflow coverage
- `tests/testthat/test-causal-knowledge-base.R`: Scientific knowledge base validation (28 tests)

#### **Advanced Test Suites:**
- `tests/testthat/test-consistency-fixes.R`: Validates consistency fixes (circular dependencies, icon standardization)
- `tests/testthat/test-performance-regression.R`: Performance regression testing and memory monitoring
- `tests/testthat/test-preventive-controls.R`: Preventive controls functionality and vocabulary integration
- `tests/testthat/test-guided-workflow-integration.R`: Complete guided workflow system with state management tests
- `tests/testthat/test-enhanced-themes.R`: Bootstrap theme integration and UI component testing
- `tests/testthat/test-workflow-fixes.R`: **NEW v5.3.2** Workflow navigation, templates, validation, export & load progress
- `tests/fixtures/test_data.R`: Mock data and test fixtures with realistic scenarios
- `tests/fixtures/realistic_test_data.R`: Enhanced realistic test data matching Excel file structure
- `tests/comprehensive_test_runner.R`: **ENHANCED v5.3.2** Advanced test runner with workflow fixes testing

### New Testing Capabilities (Version 5.1)
- **Parallel Test Execution**: Faster test runs with concurrent testing
- **Performance Benchmarking**: Automated performance regression detection
- **Memory Usage Monitoring**: Prevents memory leaks in long-running processes
- **Bootstrap Theme Testing**: Validates UI components across all 21 themes
- **State Persistence Testing**: Ensures data integrity across application sessions
- **Error Recovery Testing**: Validates graceful handling of edge cases and failures
- **Cross-Platform Compatibility**: Testing across Windows, macOS, and Linux environments
- **Database Integration Testing**: **NEW** Tests for future database connectivity features

### Enhanced Test Coverage (Version 5.1)
- **Unit Tests**: extensive testthat coverage of core R files (precise % in the `test-results` CI artifact, `tests/coverage_report.html`; previous "95%+" claim was unverified)
- **Integration Tests**: Complete workflow testing with realistic user scenarios
- **Performance Tests**: Automated benchmarking for datasets up to 10,000+ entries
- **UI/UX Tests**: Theme compatibility and responsive design validation
- **Security Tests**: Input validation and data sanitization testing
- **Regression Tests**: Automated detection of breaking changes
- **Load Tests**: Application behavior under heavy concurrent usage
- **Data Quality Tests**: Enhanced validation of Excel import/export consistency
- **AI Linking Tests**: **NEW** Validation of semantic similarity algorithms and causal relationship detection

## Development Framework (Version 5.1.0)

### Modern Development Infrastructure
- **Reactive Programming**: Enhanced reactive patterns with improved performance and debouncing
- **Modular Architecture**: Clean separation of concerns across R files with optimized loading
- **Error Handling**: Comprehensive try-catch blocks with user-friendly messaging and recovery
- **Code Quality**: Enhanced coding standards with automated validation and consistent styling
- **Memory Management**: Optimized memory usage for large datasets with smart caching
- **Logging System**: Structured logging for debugging, monitoring, and performance tracking
- **Version Control Integration**: Enhanced git workflow with automated testing and deployment

### Logging Standards

The application uses a structured logging system defined in `config/logging.R`. Follow these guidelines:

**Preferred logging functions** (after global.R loads):
```r
bowtie_log("Message", level = "info")   # General logging
log_info("Info message")                 # Info level
log_warning("Warning message")           # Warning level
log_error("Error message")               # Error level
log_debug("Debug message")               # Debug level (verbose)
log_success("Success message")           # Success level
```

**Early loading files** (before logging.R):
- Files like `config.R`, `constants.R` load before the logging system
- Use `cat()` wrapped in `if (interactive())` for these files
- Add a comment explaining why `cat()` is used

**Avoid**:
- Raw `cat()` in files that load after `global.R`
- Multiple logging patterns in the same file
- Logging without level indicators

**Never use after global.R loads:**
- `message()` — bypasses centralized logging configuration
- `warning()` — bypasses centralized logging configuration
- `print()` — use `log_debug()` instead

### Naming Conventions

Follow these naming standards for consistency:

| Element | Convention | Example |
|---------|------------|---------|
| Functions | `snake_case` | `load_vocabulary()`, `get_cache_stats()` |
| Reactive values | `camelCase` | `hasData`, `currentLanguage` |
| Constants | `UPPER_SNAKE_CASE` | `CACHE_MAX_SIZE`, `COLOR_PRIMARY` |
| Local variables | `snake_case` | `file_path`, `cache_key` |
| Function parameters | `snake_case` | `include_blank`, `max_size` |

**Current function names (snake_case)** — the previous camelCase names listed in older docs were renamed and **no longer exist** (calling them raises "could not find function"):
- `generate_environmental_data_fixed()` (was `generateEnvironmentalDataFixed`)
- `validate_data_columns_detailed(data)` returns `list(valid, missing)` — use this when you need `$missing`. `validate_data_columns(data)` (no `_detailed`) returns only the scalar `valid`, used by tests; **calling `$valid` on it crashes** (this was a real bug in the upload handler — `$ operator is invalid for atomic vectors` — silently swallowed by tryCatch).
- `calculate_risk_level(L, S)` returns the numeric L×S product. `classify_risk_product(score)` categorizes a 1–25 product to "Low"/"Medium"/"High" — single source of truth for the 6/15 cutoffs.
- `get_risk_color(risk_level)` (utils.R, 3-level: takes numeric score OR "Low"/"Medium"/"High") vs `get_risk_color_band(risk_level)` (constants.R, 5-level: "critical"/"high"/"medium"/"low"/"negligible") — **two distinct functions**, do not confuse.
- `create_bowtie_nodes_fixed()`, `create_bowtie_edges_fixed()` (were the camelCase `…Fixed` variants). Node labels use `font multi="html"` and tooltips are HTML — user-supplied text is escaped at column ingress inside the function.

**When adding new functions**: Always use `snake_case`. Example:
```r
# Good
calculate_risk_score <- function(likelihood, impact) { ... }

# Avoid (legacy pattern)
calculateRiskScore <- function(likelihood, impact) { ... }
```

### Development Tools and Setup
- **Package Management**: Automatic dependency resolution and installation
- **Development Server**: Hot reload capabilities for faster development
- **Code Validation**: Automated syntax checking and style validation
- **Performance Profiling**: **NEW** Built-in performance monitoring tools
- **Documentation**: Comprehensive inline documentation and examples

### Enhanced Build System (Version 5.1)
```r
# Development commands
source("app.R")                          # Run application (local only)
Rscript start_app.R                      # Run application (network ready)
Rscript tests/comprehensive_test_runner.R  # Full test suite
Rscript utils/performance_benchmark.R      # Performance analysis
Rscript utils/code_quality_check.R         # Code quality validation
```

### Framework Versions (Current)
- **R Version**: 4.4.3+ (recommended)
- **File Extension Standard**: All R files use the `.R` extension (`bowtie_bayesian_network.R` was renamed from `.r` in December 2026 so it loads on case-sensitive filesystems such as Linux CI and the production server).
- **Shiny**: 1.8.0+ with Bootstrap 5 support
- **visNetwork**: 2.1.0+ for interactive diagrams
- **DT**: 0.24+ for enhanced data tables
- **plotly**: 4.10.0+ for interactive charts
- **bnlearn**: 4.8+ for Bayesian networks
- **BioConductor**: 3.17+ packages
- **Bootstrap**: 5.x with Zephyr theme
- **Node.js**: Not required (pure R implementation)

### Deployment Infrastructure
- **Environment Management**: Support for development, testing, and production environments
- **Configuration Management**: Environment-specific configuration files
- **Asset Optimization**: Optimized loading of CSS, JS, and image assets
- **Scalability**: Designed for multi-user concurrent access
- **Security**: Enhanced input validation and sanitization
- **Network Deployment**: Optimized for local network and online access

## Network Access & Security (Version 5.1.0)

### Network Configuration
The application is configured for secure network access with the following settings:
- **Host**: `0.0.0.0` (allows external connections)
- **Port**: `3838` (standard Shiny server port)
- **Protocol**: HTTP (HTTPS can be configured with reverse proxy)

### Access Methods
1. **Local Development**:
   - `http://localhost:3838` - Local machine only
   - Ideal for development and testing

2. **Local Network Access**:
   - `http://[LOCAL_IP]:3838` - Accessible to devices on same network
   - Example: `http://192.168.1.8:3838`
   - Perfect for team collaboration and local presentations

3. **Internet Access** (requires additional setup):
   - Router port forwarding (3838 → internal IP)
   - Dynamic DNS for permanent URL
   - Cloud deployment (AWS, Google Cloud, etc.)

### Security Features
- **Input Validation**: All user inputs sanitized and validated
- **Session Management**: Secure session handling for multi-user access
- **Data Protection**: No sensitive data logged or exposed
- **Network Security**: Local network access by default (no internet exposure)
- **File Security**: Controlled file upload/download with validation

### Firewall and Network Setup
```bash
# Windows Firewall (if needed)
netsh advfirewall firewall add rule name="Shiny App" dir=in action=allow protocol=TCP localport=3838

# Check if port is available
netstat -an | findstr :3838
```

### Multi-User Support
- **Concurrent Sessions**: Multiple users can access simultaneously
- **Session Isolation**: Each user has independent session state
- **Performance Optimization**: Optimized for up to 50 concurrent users
- **Memory Management**: Automatic cleanup of inactive sessions

### Network Troubleshooting
1. **Cannot Access from Network**:
   - Verify firewall settings allow port 3838
   - Check if app is running with `0.0.0.0` host (not `127.0.0.1`)
   - Confirm devices are on same network subnet

2. **Performance Issues**:
   - Monitor memory usage during high load
   - Check network bandwidth for large data transfers
   - Consider increasing R memory limits for large datasets

3. **Connection Timeouts**:
   - Increase Shiny session timeout if needed
   - Check router/network stability
   - Verify app server is responsive

### Production Deployment Options
1. **Shiny Server** (Recommended for teams):
   ```bash
   # Install Shiny Server on Linux
   sudo apt-get install gdebi-core
   wget https://download3.rstudio.org/ubuntu-18.04/x86_64/shiny-server-1.5.20.1002-amd64.deb
   sudo gdebi shiny-server-1.5.20.1002-amd64.deb
   ```

2. **Docker Deployment**:
   ```dockerfile
   FROM rocker/shiny:latest
   COPY . /srv/shiny-server/bowtie_app/
   EXPOSE 3838
   ```

3. **Cloud Deployment**:
   - **ShinyApps.io**: Easy deployment with rsconnect
   - **AWS EC2**: Full control over server environment
   - **Google Cloud Run**: Containerized deployment
   - **Azure Container Instances**: Scalable cloud hosting

## Quick Start Deployment Guide

### 1. Prerequisites Check
```r
# Check R version (4.4.3+ recommended)
R.version.string

# Install required packages if missing
install.packages(c("shiny", "bslib", "DT", "readxl", "openxlsx",
                   "ggplot2", "plotly", "dplyr", "visNetwork"))
```

### 2. Launch Application
```bash
# Navigate to application directory
cd /path/to/bowtie_app

# Start network-ready application
Rscript start_app.R
```

### 3. Access and Test
- **Local**: http://localhost:3838
- **Network**: http://[YOUR_IP]:3838
- **Current**: http://192.168.1.8:3838

### 4. Complete Guided Workflow
1. Navigate to "Guided Workflow" tab
2. Complete steps 1-6 (if not already done)
3. Navigate to steps 7-8
4. Click "🔄 Export to Main App" in step 8
5. View bowtie diagram in automatically opened tab

### 5. Verify All Features
- ✅ Guided workflow (8 steps)
- ✅ Bowtie diagram visualization
- ✅ Bayesian network analysis
- ✅ Data import/export
- ✅ Risk matrix analysis
- ✅ Multi-user access

## Development Framework (Version 5.2 Advanced)

### Modern Development Infrastructure
The application now includes a comprehensive development framework with advanced tooling and automation:

#### **Enhanced Development Configuration (`dev_config.R`)**
- **Hot Reload System**: Automatic file change detection and application restart
- **Performance Profiling**: Real-time memory monitoring and performance metrics
- **Development Logger**: Enhanced logging with file output and categorization
- **Icon Standardization Validator**: Automatic validation of consistent icon usage
- **Dependency Validator**: Checks for circular dependencies and import issues

#### **Development Tools and Commands**
```r
# Load development environment
source("dev_config.R")

# Available development functions
dev_log("INFO", "Development message", "CATEGORY")
dev_profile("event_name")  # Performance profiling
validate_icon_usage()      # Icon consistency check
validate_dependencies()    # Dependency structure validation
```

#### **Advanced Features**
- **Hot Reload**: Automatic application restart on file changes
- **Memory Monitoring**: Real-time memory usage tracking
- **Performance Profiling**: Startup time and operation benchmarking
- **Code Quality Validation**: Automated consistency checks
- **Development Server**: Enhanced development server with debugging features

### Advanced Performance Benchmarking (`utils/advanced_benchmarks.R`)

#### **Consistency Fixes Performance Analysis**
- **Module Loading Performance**: Tests impact of circular dependency fixes
- **Icon Rendering Optimization**: Benchmarks icon standardization performance
- **Memory Usage Analysis**: Monitors memory impact of consistency improvements

#### **Performance Regression Detection**
- **Baseline Comparison**: Compares current performance against established baselines
- **Automated Regression Testing**: Detects performance degradation automatically
- **Comprehensive Reporting**: Generates detailed HTML performance reports

#### **Performance Testing Commands**
```r
# Run consistency fixes analysis
source("utils/advanced_benchmarks.R")
consistency_results <- benchmark_consistency_fixes()

# Detect performance regressions
regression_results <- detect_performance_regression()

# Run complete performance suite
all_results <- run_complete_performance_suite()

# Start real-time monitoring
start_performance_monitor(interval_seconds = 5)
```

### CI/CD Pipeline Integration

#### **GitHub Actions Workflow (`.github/workflows/test.yml`)**
Runs on pushes to `main`/`develop` and on pull requests to `main` (Ubuntu, R 4.4.3):
- **Dependencies**: `r-lib/actions/setup-r-dependencies` (binary packages, cached); the package list mirrors `global.R` plus test tools
- **Tests**: the full testthat suite; the job fails if any test file outside the `known_broken` list (currently empty) has a failure or error
- **Coverage**: `tests/coverage_runner.R` (covr), uploaded as the `test-results` build artifact (the project does not use Codecov)

The older `ci-cd-pipeline.yml` (multi-version, performance, security and deployment jobs) was removed in December 2026: it had failed on every run and GitHub had disabled it.

#### **Docker Containerization**
- **Multi-stage Dockerfile**: Optimized for development, testing, and production
- **Docker Compose**: Complete orchestration with monitoring and load balancing
- **Development Containers**: Hot reload enabled development environment
- **Production Deployment**: Optimized containers for production use

#### **Container Commands**
```bash
# Production deployment
docker-compose up bowtie-app

# Development environment
docker-compose --profile dev up bowtie-app-dev

# Run tests
docker-compose --profile test up bowtie-app-test

# Performance monitoring
docker-compose --profile monitoring up performance-monitor
```

### Enhanced Testing Framework (Version 5.2)

#### **New Test Categories**
- **Consistency Fixes**: Validates architectural improvements and fixes
- **Performance Regression**: Automated performance monitoring and alerting
- **Icon Standardization**: Ensures consistent icon usage across interfaces
- **Dependency Structure**: Validates proper module loading and imports

#### **Advanced Test Features**
- **Parallel Test Execution**: Faster test runs with concurrent testing
- **Memory Usage Monitoring**: Prevents memory leaks in long-running processes
- **Performance Benchmarking**: Automated performance regression detection
- **CI/CD Integration**: Seamless integration with GitHub Actions pipeline

### Development Workflow (Version 5.2)

#### **Enhanced Development Commands**
```bash
# Start development environment
source dev_config.R

# Run comprehensive tests
Rscript tests/comprehensive_test_runner.R

# Performance analysis
Rscript utils/advanced_benchmarks.R

# Build and test with Docker
docker-compose --profile dev up

# Deploy to production
docker-compose --profile production up
```

#### **Quality Assurance Pipeline**
1. **Local Development**: Hot reload, performance monitoring, code validation
2. **Testing**: Comprehensive test suite with performance regression detection
3. **CI/CD**: Automated testing, security scanning, and deployment preparation
4. **Production**: Containerized deployment with monitoring and scaling

#### **Key Improvements in Version 5.2**
- **Resolved Consistency Issues**: Eliminated circular dependencies and standardized icons
- **Advanced Performance Monitoring**: Real-time performance tracking and regression detection
- **Modern CI/CD Pipeline**: Automated testing, security scanning, and deployment
- **Container Orchestration**: Docker and Docker Compose for all environments
- **Enhanced Developer Experience**: Hot reload, automated validation, and comprehensive tooling

# Shell Command Rules

When writing bash commands, strictly follow these rules to avoid triggering security permission prompts:

## No backslash-escaped whitespace
- Never escape spaces with backslashes (e.g. My\ File.txt)
- Always use double quotes around paths containing spaces: "My File.txt"
- Quote all variable expansions and file paths as a default habit
- This avoids the "Contains backslash-escaped whitespace" security block

## No $() command substitution
- Never use $() or backtick substitution in inline bash commands
- Instead, run the inner command first as a separate bash call, read its output, then use the literal value in the next command
- When possible, rewrite using pipes and xargs (e.g. pgrep python | xargs kill instead of kill $(pgrep python))

## No ${} parameter substitution
- Never use ${} parameter expansion in inline bash commands (e.g. ${VAR}, ${VAR:-default}, ${#VAR}, ${VAR%%pattern})
- Instead, use plain $VAR when a simple variable reference is needed
- If you need string manipulation like trimming or defaults, do it in a prior step and store the result in a variable, or write the logic to a temporary .sh script and execute that
- For complex variable operations, prefer a Python one-liner or a separate script file

## No multi-line commands with comments
- Never include # comments inside inline multi-line bash commands
- If a command requires multiple lines with comments, write it to a temporary script file in /tmp/ and execute that file instead
- Prefer collapsing short multi-line commands into a single line joined with &&

## No quoted newlines followed by # lines
- Never produce a bash command where a quoted string contains a newline followed by a line starting with #
- This pattern triggers the "quoted newline followed by a #-prefixed line" security block
- If you need multi-line strings that include comment-like lines, write them to a file first using a separate bash call, or use printf instead of echo with literal newlines
- Avoid heredocs (cat << EOF) that contain # lines inside inline bash commands; write the content to a file in a prior step instead

## No output redirection with >
- Never use > or >> to redirect output to files in inline bash commands
- Instead, use the Write/Edit file tool to create or modify files directly
- If command output needs to be saved, run the command first, read the output, then write it to a file using the file editing tool
- For cases where redirection is truly unavoidable, write the full command in a temporary .sh script and execute that

## No cd && git compound commands
- Never chain cd <path> && git <cmd>
- Use git -C <path> <cmd> instead

## General principles
- Prefer multiple simple, single-line bash calls over one complex compound command
- For anything that cannot be expressed as a clean single-line command, write a temporary .sh script and run it
- Always use double quotes around paths, variables, and arguments containing spaces or special characters