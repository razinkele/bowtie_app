# SES-Style Connection Review for Step 8 — Design Spec

## Goal

Replace the flat connections table in Step 8 (Review & Adjust) with a batch-tabbed, card-based connection review module adapted from the MarineSABRES SES Toolbox, adding per-connection risk assessment (likelihood, severity, confidence) with approve/reject workflow and auto-scroll.

## Context

The current Step 8 has a DT table listing all connections with a click-to-toggle enabled/disabled mechanism and a type filter dropdown. Stakeholder feedback indicates this is not intuitive — users want to review connections grouped by type, with the ability to assess risk properties per connection.

The SES Toolbox (`modules/connection_review_tabbed.R`) implements a sophisticated card-based review with 13 semantic batch categories, polarity/strength/confidence sliders, approve/reject per connection, batch operations, and auto-scroll. We adapt this pattern for the bowtie domain with 4 batch categories and risk-focused properties.

## Architecture

### New Module: `guided_workflow_connection_review.R`

A self-contained Shiny module with UI generator and server logic. Sourced by `guided_workflow.R` and wired into Step 8.

**Exports:**
- `connection_review_ui(ns, connections, batches)` — generates the full tabbed UI
- `connection_review_server(input, output, session, connections_reactive, ns)` — returns a reactive with approved connections + amended properties

### 4 Batch Categories (Bowtie Connection Types)

| Batch | From Type | To Type | Icon |
|-------|-----------|---------|------|
| Activity → Pressure | Activity | Pressure | `arrow-right` |
| Control → Pressure | Preventive Control | Pressure/Activity | `shield-halved` |
| Consequence → Protective | Consequence | Protective Control | `life-ring` |
| Escalation → Control | Escalation Factor | Control | `bolt` |

### Connection Card Properties

Each connection card displays:
- **From → To** names (bold header)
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

### Overall Progress Dashboard (Top of Step 8)

- Total connections count
- Approved count (green badge)
- Rejected count (red badge)
- Pending count (gray badge)
- Overall progress bar (% approved of total)
- "Approve All Remaining" button — approves all pending with default values

### Per-Tab Header

- Tab title with icon
- Progress badge: "N/M approved" with color coding:
  - Green (100% approved)
  - Yellow (50-99%)
  - Orange (1-49%)
  - Gray (0%)
- "Approve All" / "Reject All" batch buttons

### Auto-Scroll Behavior

After clicking Approve or Reject:
1. Mark the current card with approved/rejected styling
2. Find the next pending card in the same batch
3. Scroll to it smoothly
4. If no more pending in this batch, show "Batch complete!" notification
5. DOM retry: if target element not found, retry 3 times at 200ms intervals

## Data Flow

### Input

`build_unified_connections()` (existing function) produces a data frame:
```
from | to | type | enabled
```

### Categorization

New `categorize_bowtie_connections(conn)` function maps `type` column to batch:
- `"activity_pressure"` → Batch 1
- `"control_pressure"` → Batch 2
- `"consequence_protective"` → Batch 3
- Other → Batch 4 (Escalation, or uncategorized)

### Reactive State

```r
review_state <- reactiveValues(
  approved = integer(0),        # Vector of row indices
  rejected = integer(0),        # Vector of row indices
  amended_data = list(),        # List keyed by index: list(likelihood, severity, confidence, notes)
  batches = list()              # Categorized batch info
)
```

### Output

`reviewed_selections` reactive returns:
```r
list(
  activities = ...,             # Existing: character vector of included activities
  pressures = ...,              # Existing: character vector of included pressures
  preventive_controls = ...,    # Existing
  consequences = ...,           # Existing
  protective_controls = ...,    # Existing
  connections = approved_conn,  # Data frame: only approved connections
  connection_properties = data.frame(
    From = ..., To = ..., Type = ...,
    Likelihood = ..., Severity = ..., Confidence = ...,
    Notes = ...
  )
)
```

## Files

| File | Action | Description |
|------|--------|-------------|
| `guided_workflow_connection_review.R` | CREATE | New module: UI + server for tabbed card review |
| `guided_workflow_ui.R` | MODIFY | Replace connections tab content in `generate_step8_ui` with `connection_review_ui()` call |
| `guided_workflow.R` | MODIFY | Source new module, wire up server, replace old connections table/toggle code, update `reviewed_selections` reactive |
| `tests/testthat/test-connection-review.R` | CREATE | Unit tests for categorization, progress, state management |

## What Gets Removed from guided_workflow.R

- `review_connections_table` renderDT (~line 2455)
- `connection_type_filter` selectInput handler
- `review_connections_table_rows_selected` observeEvent (toggle handler)
- `connections_count_summary` renderUI
- `review_connections_data` reactiveVal (replaced by module's internal state)

## What Gets Kept

- Element checkboxes tabs (Activities, Pressures, Preventive Controls, Consequences, Protective Controls) — unchanged
- Unconnected nodes alert — unchanged
- Select All / Deselect All buttons — unchanged
- Element count summaries — unchanged

## Error Handling

- **Empty batches:** Tab shows "No connections in this category" with gray "0" badge
- **All approved shortcut:** "Approve All Remaining" approves every pending connection with default slider values (3/3/3)
- **Auto-scroll retry:** 3 attempts at 200ms intervals if DOM element not ready
- **Back-navigation:** `persist_current_step_data` saves approved/rejected/amended lists to `workflow_state()$project_data$review_state`. On re-entering Step 8, state is restored
- **Connection changes:** On re-entry, new connections (not in approved/rejected) start as pending. Removed connections are pruned from approved/rejected lists
- **Slider validation:** Shiny sliderInput constrains 1-5. Notes capped at 500 chars via `maxlength` attribute

## Testing

- `categorize_bowtie_connections()` — mixed types, empty, single-type
- `create_connection_card()` — valid HTML, correct ns prefix, slider IDs
- Progress badge calculation — 0%, partial, 100%, color coding
- State round-trip — JSON serialize/restore preserves approved/rejected/amended
- `reviewed_selections` — returns only approved connections with properties
- Edge cases — all approved, all rejected, empty, single connection
