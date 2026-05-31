# Feedback Status Tracking & Resolver Skill — Design

**Date:** 2026-05-31
**Status:** Approved (design phase)
**Author:** Claude Code session (brainstorming)

## Problem

The app already has a feedback mechanism on the *submission* side:

- **UI** — `ui_content_sections.R::get_feedback_content()`: a submit form (type =
  bug / suggestion / feature / comment, area, subject, description, priority,
  optional email), a "recent submissions" sidebar, and an admin-only "All
  Feedback" table with type/priority filters and CSV export.
- **Server** — `server_modules/feedback_module.R`: writes each entry as a JSON
  file to `data/feedback/`, with admin gating via `current_user$role == "admin"`.
- **Schema** (current): `id, timestamp, type, area, subject, description,
  priority, email, app_version, session_id`.

**Gap:** there is no `status` field. Nothing records whether an item is open,
being worked on, or fixed — so feedback cannot be "marked fixed/addressed," and
there is no developer-facing workflow to triage and resolve the queue.

This design adds (A) status/resolution tracking to the existing mechanism, and
(B) a checkpointed skill/workflow that reads the queue, helps fix items, and
writes status back.

## Decisions (from brainstorming)

- **Scope:** extend the existing JSON-file mechanism (do not rebuild) **and**
  build the resolver skill.
- **Status control:** both the in-app admin UI **and** the skill can change
  status — via a single shared write-path to avoid schema drift.
- **Lifecycle:** `open → in_progress → resolved`, plus terminal `wont_fix` and
  `duplicate`. Each transition records a note; resolutions also record the
  resolving app version and timestamp.
- **Skill autonomy:** checkpointed per item — propose fix, implement, test, show
  result, ask before marking resolved.
- **Resolve gate:** the targeted `testthat` file(s) for the touched area must be
  green (add a regression test for bugs) **and** a resolution note is required.
- **Write-path:** Option A — a shared pure-R helper (`feedback_storage.R`) used
  by both the Shiny UI and the skill.
- **`status_history`:** kept (lightweight audit array; cheap and useful).
- **Out of scope:** the existing `Bug_reports/*.docx` and `Feedback/*.xlsx`
  stakeholder files are not ingested.

## Architecture

```
              ┌────────────────────────────┐
              │ feedback_storage.R (pure R) │   single source of truth
              │  VALID_FEEDBACK_STATUSES    │   - no Shiny dependency
              │  list_feedback()            │   - independently testable
              │  read_feedback()            │   - atomic write
              │  update_feedback_status()   │
              └─────────────┬───────────────┘
                            │ sourced by              │ invoked via Rscript -e
            ┌───────────────┴──────────┐        ┌──────┴────────────────────────┐
            │ server_modules/          │        │ .claude/skills/resolve-feedback│
            │ feedback_module.R        │        │ /SKILL.md (manual invocation)  │
            │  - admin status panel    │        │  - read open queue             │
            │  - status badges         │        │  - fix → test → mark resolved  │
            └───────────┬──────────────┘        └────────────────────────────────┘
                        │ renders
            ┌───────────┴──────────────┐
            │ ui_content_sections.R     │
            │  - Status column + filter │
            │  - status-edit panel      │
            └───────────────────────────┘
                        │ reads/writes
            ┌───────────┴──────────────┐
            │ data/feedback/*.json      │
            └───────────────────────────┘
```

## Part A — App extension (status tracking)

### A1. Schema additions

Each feedback JSON gains these fields (all optional for backward compatibility;
a file missing `status` is treated as `"open"`):

| Field | Type | Default | Meaning |
|-------|------|---------|---------|
| `status` | string enum | `"open"` | open / in_progress / resolved / wont_fix / duplicate |
| `resolution_note` | string | `""` | Why/how it was resolved or dismissed |
| `resolved_version` | string | `""` | App version at resolution time |
| `resolved_at` | string | `""` | Timestamp `YYYY-MM-DD HH:MM:SS` |
| `resolved_by` | string | `""` | Admin username or `"skill"` |
| `updated_at` | string | `""` | Timestamp of last status change |
| `status_history` | array | `[]` | `{at, from, to, by, note}` per transition |

The 4 existing files (test data) are left untouched on disk; the loader defaults
their `status` to `"open"` at read time. No migration script is required.

### A2. `feedback_storage.R` (new, pure R — no Shiny)

```
VALID_FEEDBACK_STATUSES <- c("open", "in_progress", "resolved",
                             "wont_fix", "duplicate")

list_feedback(status = NULL, feedback_dir = "data/feedback")
  # → data.frame of all entries (or filtered by status), status defaulted to "open"

read_feedback(id, feedback_dir = "data/feedback")
  # → list (single record) or NULL if not found

update_feedback_status(id, new_status, note = "", resolved_by = "",
                       version = NULL, feedback_dir = "data/feedback")
  # → list(success = TRUE/FALSE, message = ..., record = ...)
  # Validates: id exists; new_status %in% VALID_FEEDBACK_STATUSES.
  # Sets updated_at; for resolved/wont_fix/duplicate sets resolved_* fields.
  # Appends a status_history entry {at, from, to, by, note}.
  # Atomic write: write to a temp file, then rename over the target.
```

Design notes:
- No Shiny, no global state — callable from `Rscript` and from tests.
- `version` defaults to `APP_VERSION` if available, else `"unknown"`.
- Returns a structured result rather than stopping, so the UI can show a message.

### A3. `feedback_module.R` changes

- `source("feedback_storage.R")` (path resolved relative to app root).
- `load_all_feedback()` adds a `Status` column (default `"open"` for legacy).
- New `selectInput("filter_feedback_status", ...)` honored in the admin table.
- **Admin status-edit panel** (admin-gated): when a table row is selected, show
  the selected item's id/subject, a `selectInput` of `VALID_FEEDBACK_STATUSES`
  preset to the current status, a resolution-note `textAreaInput`, and an
  "Update status" `actionButton`. The button's `observeEvent` calls
  `update_feedback_status(id, new_status, note, resolved_by =
  current_user$username, version = APP_VERSION)`, then refreshes
  `feedback_data()` and shows a status message. (`current_user` fields available:
  `logged_in`, `role`, `username`, `display_name`, `login_time`.)
- **Submitter sidebar** (`recent_feedback_list`): add a status badge so users see
  e.g. "Resolved" on their own items.
- **Summary stats**: add open / in_progress / resolved counts.

### A4. `ui_content_sections.R` changes

- Add a `Status` column to the admin `DT` table.
- Add the status filter `selectInput` alongside the existing type/priority filters.
- Add the status-edit panel container (a card shown when a row is selected),
  with the inputs listed in A3. Inputs render only for admins.

## Part B — Resolver skill

`.claude/skills/resolve-feedback/SKILL.md`, matching existing project skills:
`disable-model-invocation: true` (manual invocation only).

Workflow (checkpointed per item):

1. **Load queue** — `Rscript -e "source('feedback_storage.R');
   cat(jsonlite::toJSON(list_feedback('open'), ...))"`. Parse and present a
   prioritized list (priority critical→low, then oldest first).
2. **Pick an item** — present its full detail (subject, description, area, type).
3. **(Optional) mark in_progress** via `update_feedback_status(id, "in_progress")`.
4. **Investigate & fix** — for `bug` items invoke the `systematic-debugging`
   skill first; for `suggestion`/`feature` use `brainstorming` if the change is
   non-trivial. Implement the fix following repo conventions.
5. **Resolve gate** — run the targeted `testthat` file(s) for the touched area
   (use the `run-tests` skill or `testthat::test_file(...)`); for bugs add a
   regression test. Confirm green. Require a resolution note.
6. **Checkpoint** — show the diff + test result; ask the user before marking.
7. **Mark** — on approval call `update_feedback_status(id,
   "resolved" | "wont_fix" | "duplicate", note, resolved_by = "skill",
   version = APP_VERSION)`.
8. **Repeat or stop** — after each item, ask whether to continue to the next.
9. **Summary** — at the end, report what was resolved / deferred / skipped.

The skill cross-references `run-tests` and `systematic-debugging`, and notes the
`data/feedback` location and the JSON schema fields it writes.

## Testing

`tests/testthat/test-feedback-status.R`:

- A legacy file without `status` loads as `"open"`.
- `update_feedback_status` rejects an unknown id (success = FALSE).
- `update_feedback_status` rejects an invalid status value (success = FALSE).
- A valid transition writes `status`, `updated_at`, and (for terminal states)
  `resolved_*` fields correctly.
- `status_history` gains one entry per successful transition with correct
  `from`/`to`.
- Atomic write: the target file remains valid JSON after an update (no partial
  write), verified by re-reading.

Tests run against a temp `feedback_dir` fixture so they never touch real data.

## Error handling

- `update_feedback_status` validates id existence and status membership, and
  returns `list(success, message, record)` rather than stopping — the UI surfaces
  `message`; the skill checks `success`.
- **Atomic write** (temp file + `file.rename`) prevents a half-written JSON from
  corrupting an entry if the process is interrupted.
- **Concurrency**: admin UI and skill may both write; this is last-write-wins,
  which is acceptable for the expected single-maintainer usage and is documented
  in the skill and module.
- The loader skips and logs unparseable files (existing behavior) so one bad file
  does not break the table.

## Files touched

| File | Change |
|------|--------|
| `feedback_storage.R` | **new** — pure-R storage/status helper |
| `server_modules/feedback_module.R` | source helper; status column, filter, admin edit panel, badges, stats |
| `ui_content_sections.R` | status column, status filter, status-edit panel |
| `.claude/skills/resolve-feedback/SKILL.md` | **new** — resolver workflow |
| `tests/testthat/test-feedback-status.R` | **new** — storage/status tests |
| `global.R` | add `source("feedback_storage.R")` (alongside the `utils.R` block, ~line 101) so it loads before `server_modules/feedback_module.R` is sourced at line 226 |

## Out of scope (possible future work)

- Ingesting `Bug_reports/*.docx` and `Feedback/*.xlsx` stakeholder files into the
  queue (different format/source).
- Notifying submitters by email when their item is resolved.
- Linking resolutions to git commit SHAs / PRs.
