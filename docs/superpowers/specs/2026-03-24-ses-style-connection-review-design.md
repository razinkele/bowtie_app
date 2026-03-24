# SES-Style Connection Review for Step 8 — Design Spec

## Goal

Replace the flat connections table in Step 8 (Review & Adjust) with a batch-tabbed, card-based connection review module adapted from the MarineSABRES SES Toolbox, adding per-connection risk assessment (likelihood, severity, confidence) with approve/reject workflow and auto-scroll.

## Context

The current Step 8 has a DT table listing all connections with a click-to-toggle enabled/disabled mechanism and a type filter dropdown. Stakeholder feedback indicates this is not intuitive — users want to review connections grouped by type, with the ability to assess risk properties per connection.

The SES Toolbox (`modules/connection_review_tabbed.R`) implements a sophisticated card-based review with 13 semantic batch categories, polarity/strength/confidence sliders, approve/reject per connection, batch operations, and auto-scroll. We adapt this pattern for the bowtie domain with 3 batch categories and risk-focused properties.

The workflow has 9 steps. Step 8 is "Review & Adjust" and Step 9 is "Finalize & Export".

## Architecture

### New Module: `guided_workflow_connection_review.R`

A self-contained Shiny module using `moduleServer()` pattern. Sourced in `guided_workflow.R` (alongside other guided_workflow_*.R modules).

**Module interface:**
```r
# UI: returns a uiOutput placeholder (dynamic rendering handled inside module)
connection_review_ui <- function(id)

# Server: takes connections reactive, returns reactive with approved connections + properties
connection_review_server <- function(id, connections_reactive, element_selections_reactive)
```

The module owns all connection review state internally. The parent (`guided_workflow.R`) passes connections in and reads approved results out.

**Dynamic UI re-rendering:** The module uses `renderUI()` internally to regenerate cards whenever the input `connections_reactive` changes (e.g., user navigates back, adds elements, returns to Step 8). On re-entry, existing review state is matched by composite key and preserved.

### 3 Batch Categories (Bowtie Connection Types)

| Batch | Type Key | From | To | Icon |
|-------|----------|------|----|------|
| Activity → Pressure | `activity_pressure` | Activity | Pressure | `arrow-right` |
| Control → Pressure | `control_pressure` | Preventive Control | Pressure/Activity target | `shield-halved` |
| Consequence → Protective | `consequence_protective` | Consequence | Protective Control | `life-ring` |

**Note:** Escalation factors have no connection data frame in the current codebase — they exist as a flat list with no source→target pairs. Batch 4 (Escalation → Control) is omitted. If escalation connections are added in the future, a batch can be added to `categorize_bowtie_connections()`.

### Connection Identity

Each connection is identified by a **composite key**: `paste(from, to, type, sep = "|")`. This is used instead of row indices to ensure stability across back-navigation and data changes. The `approved`, `rejected`, and `amended_data` stores use this key.

### Connection Card Properties

Each connection card displays:
- **From → To** names (bold header, escaped with `htmltools::htmlEscape()`)
- **Likelihood** slider (1-5, default 3) — "How likely is this pathway?"
- **Severity** slider (1-5, default 3) — "How severe if this pathway is active?"
- **Confidence** slider (1-5, default 3) — "How confident in this assessment?"
- **Notes** text input (optional, max 500 chars)
- **Approve** button (green) — marks connection as included with current slider values
- **Reject** button (red) — marks connection as excluded

### Card Styling

| Status | Border | Background | Opacity |
|--------|--------|------------|---------|
| Pending | Gray (#dee2e6) | Default | 100% |
| Approved | Green (#28a745) | Light green (#d4edda) | 100% |
| Rejected | Red (#dc3545) | Light red (#f8d7da) | 70% |

CSS and auto-scroll JS are inline in the module via `tags$style()` and `tags$script()` within the module's `renderUI()`, keeping the module self-contained.

### Overall Progress Dashboard (Top of Connections Section)

- Total connections count
- Approved count (green badge)
- Rejected count (red badge)
- Pending count (gray badge)
- Overall progress bar: **% approved out of total** (rejected connections count toward total, not excluded from denominator)
- "Approve All Remaining" button — approves all pending connections (respects element checkbox exclusions — skips connections where either element is unchecked)

### Per-Tab Header

- Tab title with icon
- Progress badge: "N/M approved" with color coding:
  - Green (100% approved)
  - Yellow (50-99%)
  - Orange (1-49%)
  - Gray (0%)
- "Approve All" / "Reject All" batch buttons

### Card DOM ID Scheme

Each card gets a unique DOM ID: `ns(paste0("card_", gsub("[^a-zA-Z0-9]", "_", composite_key)))`. Cards have CSS classes indicating status:
- `class="conn-card conn-pending"` (default)
- `class="conn-card conn-approved"` (after approve)
- `class="conn-card conn-rejected"` (after reject)

Auto-scroll JS uses `.conn-pending` class to find the next pending card.

### Auto-Scroll Behavior

After clicking Approve or Reject:
1. Update the card's CSS class to `conn-approved` or `conn-rejected`
2. If the next pending card is on the **current page**: scroll to it smoothly
3. If the next pending card is on a **different page**: auto-advance to that page, then scroll after render (200ms delay for DOM)
4. If **no more pending in this batch**: show "Batch complete!" notification
5. DOM retry: if target element not found, retry 3 times at 200ms intervals

### Performance: Pagination for Large Batches

If a batch has more than 20 connections, cards are paginated (20 per page) with Previous/Next page buttons. This prevents rendering 100+ slider inputs simultaneously. Cards render only for the current page. The page state is tracked per batch in `review_state$current_page` (named list keyed by batch name).

## Data Flow

### Input

`build_unified_connections()` (existing function) produces a data frame:
```
from | to | type | enabled
```

Connections where `enabled = FALSE` (from previous `disabled_connections` persistence) are initially mapped to **rejected** status. All others start as **pending**.

### Element Checkbox Interaction

The module receives `element_selections_reactive` — a reactive returning:
```r
list(
  activities = c("Shipping operations", ...),      # Character vector of checked activity names
  pressures = c("Chemical contamination", ...),    # Character vector of checked pressure names
  preventive_controls = c("Speed limits", ...),
  consequences = c("Habitat degradation", ...),
  protective_controls = c("Marine protected areas", ...)
)
```
These come from the existing Step 8 checkbox inputs (`input$review_activities`, etc.). **NULL-safety:** Shiny checkbox inputs return `NULL` when nothing is selected. The parent wraps each with `%||% character(0)` before passing to the module. When an element is unchecked:
- Connection cards involving that element show a **warning badge** ("Element excluded")
- These cards are **skipped by "Approve All"** operations
- Users can still manually approve them (the warning is advisory, not blocking)

### Categorization

`categorize_bowtie_connections(conn)` maps `type` column to batch:
- `"activity_pressure"` → Batch 1 (Activity → Pressure)
- `"control_pressure"` → Batch 2 (Control → Pressure)
- `"consequence_protective"` → Batch 3 (Consequence → Protective)

### Reactive State (Internal to Module)

```r
review_state <- reactiveValues(
  approved = character(0),      # Vector of composite keys
  rejected = character(0),      # Vector of composite keys
  amended_data = list(),        # Named list keyed by composite key:
                                #   list(likelihood, severity, confidence, notes)
  batches = list()              # Categorized batch info
)
```

### State Persistence (Back-Navigation)

The module exposes `get_review_state()` and `set_review_state(saved)` functions (returned alongside the output reactive in a list).

**persist_current_step_data integration** — add `else if (current == 8)` branch:
```r
} else if (current == 8) {
  state$project_data$review_state <- conn_review_handle$get_review_state()
}
```

**Restore on re-entry** — in the Step 8 init observer (`req(current_step_reactive() == 8)`):
```r
saved <- state$project_data$review_state
if (!is.null(saved)) {
  conn_review_handle$set_review_state(saved)
}
```

State matching uses composite keys: new connections (key not in approved/rejected) start as pending. Removed connections are pruned.

### Default Output (Before User Interaction / Step 8 Skipped)

Before the user visits Step 8, or if Step 8 is skipped entirely (Step 7 → Step 9), the module returns:
```r
list(
  approved_connections = NULL,  # Signals "no review performed"
  connection_properties = NULL
)
```

When `reviewed_selections` receives `NULL` from the module, it falls back to the existing behavior: all connections included with `Likelihood = 3, Severity = 3` (matching the current `convert_to_main_data_format()` defaults). This preserves backward compatibility.

### Module Server Return Value

The module server returns a **plain list** (not a reactive) containing:
```r
conn_review_handle <- connection_review_server("conn_review", connections_reactive, element_selections_reactive)

# conn_review_handle is a list with 3 elements:
# 1. A reactive for approved connections + properties
conn_review_handle$result()  # Returns:
#   list(
#     approved_connections = data.frame(from, to, type),
#     connection_properties = data.frame(From, To, Type, Likelihood, Severity, Confidence, Notes)
#   )
#   Returns list(approved_connections = NULL, connection_properties = NULL) before user interaction

# 2. A function to get serializable state for persistence
conn_review_handle$get_review_state()
#   Returns: list(approved, rejected, amended_data) — all keyed by composite key

# 3. A function to restore state from persistence
conn_review_handle$set_review_state(saved)
```

The parent's `persist_current_step_data` uses `conn_review_handle$get_review_state()` (direct function call, not through a reactive). The parent's `reviewed_selections` reactive uses `conn_review_handle$result()` (calling the reactive).

The parent's `reviewed_selections` reactive merges this with element checkbox selections:
```r
list(
  activities = ...,             # From element checkboxes
  pressures = ...,
  preventive_controls = ...,
  consequences = ...,
  protective_controls = ...,
  connections = module_output$approved_connections,
  connection_properties = module_output$connection_properties
)
```

### Downstream Consumption

`connection_properties` is used by:
- `convert_to_main_data_format()` in `guided_workflow_conversion.R` — maps Likelihood/Severity per connection into the bowtie data frame's risk columns
- Excel export — includes a "Connection Risk Assessment" sheet with the properties
- The Bayesian network module can optionally use Confidence values as prior probability weights (future enhancement, not required for initial implementation)

### Property Mapping Strategy

**Important:** The current `convert_to_main_data_format()` builds the bowtie data frame via `rep_len()` vector recycling. Rows do NOT represent meaningful Activity→Pressure pairs — the function's own comment says "Row-level pairings from recycling are NOT meaningful relationships."

Therefore, `connection_properties` is NOT mapped into the recycled data frame via left-join. Instead:

1. **Bowtie data frame:** Continues to use uniform `Likelihood = 3, Severity = 3` defaults for the main data frame (preserving backward compatibility with visualization and risk matrix). If `connection_properties` is non-NULL, the average Likelihood/Severity across all approved connections is used instead of 3.

2. **Separate export:** `connection_properties` is exported as a standalone "Connection Risk Assessment" sheet in the Excel export (`guided_workflow_export.R`, in the `export_excel` handler). The sheet has columns: `from, to, type, likelihood, severity, confidence, notes, status` (status = "approved"). This preserves the per-connection granularity without breaking the recycled data frame structure.

3. **Future enhancement:** If `convert_to_main_data_format` is ever refactored to produce one row per connection pair, the per-connection values can be mapped directly. This is NOT in scope for initial implementation.

### Column Name Convention

All data produced by the module uses **lowercase** column names (`from`, `to`, `type`) matching the `build_unified_connections()` output. The `connection_properties` data frame also uses lowercase: `from, to, type, likelihood, severity, confidence, notes`. No title-case columns.

## Files

| File | Action | Description |
|------|--------|-------------|
| `guided_workflow_connection_review.R` | CREATE | New Shiny module: `connection_review_ui()` + `connection_review_server()` |
| `guided_workflow_ui.R` | MODIFY | Replace Connections tab in `generate_step8_ui` with `connection_review_ui(ns("conn_review"))` (ns() required for nested module) |
| `guided_workflow.R` | MODIFY | Source new module, call `connection_review_server()`, replace old connections code, update `reviewed_selections` |
| `guided_workflow_conversion.R` | MODIFY | Update `convert_to_main_data_format()` to use average Likelihood/Severity from connection_properties |
| `guided_workflow_export.R` | MODIFY | Add "Connection Risk Assessment" sheet to Excel export |
| `tests/testthat/test-connection-review.R` | CREATE | Unit tests |

## What Gets Removed from guided_workflow.R

- `review_connections_data` reactiveVal initialization (~line 2365)
- `build_unified_connections()` call in the Step 8 init observer (~line 2451-2452)
- `review_connections_table` renderDT
- `connection_type_filter` selectInput and its handler
- `review_connections_table_rows_selected` observeEvent (toggle handler)
- `connections_count_summary` renderUI
- The Step 8 `disabled_connections` persistence block in `next_step` handler (~lines 833-837) — replaced by `persist_current_step_data` step 8 branch
- The same `disabled_connections` block in the `next_step` handler's Step 8 exclusions section (~lines 816-838) — replaced by module's review state

## What Gets Kept

- Element checkboxes tabs (Activities, Pressures, Preventive Controls, Consequences, Protective Controls) — unchanged
- Unconnected nodes alert — unchanged
- Select All / Deselect All buttons — unchanged
- Element count summaries — unchanged

## Error Handling

- **Empty batches:** Tab shows "No connections in this category" with gray "0" badge
- **All approved shortcut:** "Approve All Remaining" approves every pending connection (skips those with excluded elements) with default slider values (3/3/3)
- **Auto-scroll retry:** 3 attempts at 200ms intervals if DOM element not ready
- **Back-navigation:** Module state saved/restored via `get_review_state()`/`set_review_state()` through `persist_current_step_data`
- **Connection changes:** On re-entry, new connections (composite key not found) start as pending. Removed connections are pruned from approved/rejected
- **Previously disabled:** Connections with `enabled = FALSE` from prior sessions start as rejected
- **Slider validation:** Shiny sliderInput constrains 1-5. Notes capped at 500 chars via `maxlength` attribute
- **Pagination:** Batches with 20+ connections paginated to prevent UI overload

## Testing

- `categorize_bowtie_connections()` — mixed types, empty, single-type
- Composite key generation — uniqueness, special characters in names
- `create_connection_card()` — valid HTML, escaped names, correct ns prefix, slider IDs
- Progress badge calculation — 0%, partial, 100%, color coding
- State round-trip — JSON serialize/restore preserves approved/rejected/amended by composite key
- Element exclusion — cards with excluded elements flagged, skipped by batch approve
- Pagination — correct page boundaries, page navigation
- `reviewed_selections` — returns only approved connections with properties
- Edge cases — all approved, all rejected, empty batches, single connection, connection removed after approval
- Pagination + auto-scroll — cross-page navigation when next pending is on different page
- Skip Step 8 — module returns NULL, convert_to_main_data_format uses defaults (3/3)
- Property mapping — average Likelihood/Severity from approved connections used in data frame; per-connection detail in separate Excel sheet
- Re-render stability — connections change while review in progress, approved state preserved by composite key
- Batch operations during tab switch — approve all in one tab doesn't affect other tabs
