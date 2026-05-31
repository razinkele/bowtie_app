# Feedback Status Tracking & Resolver Skill — Design

**Date:** 2026-05-31 (revised 2026-06-01 after multi-angle review)
**Status:** Approved (design phase) — revised per security / R-correctness / architecture / skill-design review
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

## Build sequence (decomposition)

This spec is implemented as **two sequential plans** because Part B depends on
Part A's standalone-callable seam being proven:

- **Plan 1 — Part A:** `feedback_storage.R` + `feedback_status_cli.R` + module
  migration + `ui_content_sections.R` changes + `tests/testthat/test-feedback-status.R`.
  **Acceptance criterion:** a skill-equivalent `Rscript feedback_status_cli.R ...`
  invocation works with **no Shiny loaded** (proves `%||%`, `APP_VERSION`,
  `feedback_dir`, and atomic write all behave standalone).
- **Plan 2 — Part B:** the `resolve-feedback` SKILL.md, written only after Plan 1's
  Rscript seam is verified.

## Architecture

```
              ┌────────────────────────────┐
              │ feedback_storage.R (pure R) │   single source of truth
              │  defines its own %||%       │   - NO Shiny dependency
              │  VALID_FEEDBACK_STATUSES    │   - NO log_*(); returns messages
              │  feedback_root() / dir      │   - id validated; atomic write
              │  list_feedback()  (flat df) │   - independently testable
              │  read_feedback()  (full)    │
              │  update_feedback_status()   │
              └─────┬───────────────────┬────┘
        sourced by  │                   │ sourced by
   ┌────────────────┴───────┐    ┌──────┴───────────────────┐
   │ server_modules/        │    │ feedback_status_cli.R     │  argv wrapper
   │ feedback_module.R      │    │  Rscript <id> <status>    │  (no -e interp;
   │  - thin load wrapper   │    │  <note_file> <resolved_by>│   note via temp
   │  - admin status panel  │    └──────┬────────────────────┘   file)
   │    (server-side gated) │           │ invoked by
   │  - status badges       │    ┌──────┴───────────────────────┐
   └───────────┬────────────┘    │ .claude/skills/resolve-feedback│
               │ renders         │ /SKILL.md (manual invocation)  │
   ┌───────────┴────────────┐    └────────────────────────────────┘
   │ ui_content_sections.R   │
   │  - Status col + filter  │              data/feedback/*.json
   │  - status-edit panel    │  ◄──── read/write ────►  (one file/entry)
   └─────────────────────────┘
```

## Part A — App extension (status tracking)

### A1. Schema additions

Each feedback JSON gains these fields (all optional for backward compatibility;
a file missing `status` is treated as `"open"`):

| Field | Type | Default | Meaning |
|-------|------|---------|---------|
| `status` | string enum | `"open"` | open / in_progress / resolved / wont_fix / duplicate |
| `resolution_note` | string | `""` | Why/how it was resolved or dismissed (≤ 4000 chars) |
| `resolved_version` | string | `""` | App version at resolution time |
| `resolved_at` | string | `""` | Timestamp `YYYY-MM-DD HH:MM:SS` |
| `resolved_by` | string | `""` | Admin username or `"skill"` |
| `updated_at` | string | `""` | Timestamp of last status change |
| `status_history` | array | `[]` | `{at, from, to, by, note}` per transition |

Schema notes (from review):
- **`status_history` shape**: always an **unnamed `list()` of named lists**, never
  a bare named list, so JSON serialization stays an array of length 0/1/N. Append
  with `record$status_history <- c(record$status_history %||% list(), list(entry))`.
- **Reopen semantics**: a transition into a non-terminal state (`open` /
  `in_progress`) **clears** `resolved_at`, `resolved_version`, `resolved_by`, and
  `resolution_note` (the prior values remain in `status_history`). A transition
  into a terminal state (`resolved`/`wont_fix`/`duplicate`) sets them.
- **New submissions write `status = "open"`** explicitly (see A3) so on-disk files
  are self-describing; the read-time default only covers the 4 legacy test files.

### A2. `feedback_storage.R` (new, pure R — no Shiny, no global state)

```
`%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a   # self-contained

VALID_FEEDBACK_STATUSES <- c("open", "in_progress", "resolved",
                             "wont_fix", "duplicate")
TERMINAL_FEEDBACK_STATUSES <- c("resolved", "wont_fix", "duplicate")
FEEDBACK_ID_PATTERN <- "^FB-[0-9]{8}-[0-9]{6}-[0-9]{4}$"
MAX_RESOLUTION_NOTE_CHARS <- 4000

feedback_root()                      # resolves app root independent of cwd
feedback_dir_default()               # file.path(feedback_root(), "data", "feedback")

list_feedback(status = NULL, feedback_dir = feedback_dir_default())
  # → FLAT data.frame (one row per entry), EXCLUDING status_history.
  # Always returns a typed frame with all expected columns incl Status
  #   (0-row typed frame when dir missing/empty — never bare data.frame()).
  # Missing/empty status → "open" via robust check
  #   (is.null || length==0 || !nzchar → "open").
  # Optional status filter; unparseable files skipped (collected in result attr,
  #   not via log_*()).

read_feedback(id, feedback_dir = feedback_dir_default())
  # → full record as a list (incl status_history), or NULL if not found.
  # Reads with jsonlite::fromJSON(..., simplifyVector = FALSE) so history stays
  #   a list of lists (not a data.frame).
  # Rejects id not matching FEEDBACK_ID_PATTERN (returns NULL).

update_feedback_status(id, new_status, note = "", resolved_by = "",
                       version = NULL, feedback_dir = feedback_dir_default())
  # → list(success = TRUE/FALSE, message = ..., record = ...)
  # Validates: id matches FEEDBACK_ID_PATTERN; resolved file path is INSIDE
  #   normalizePath(feedback_dir) (path-traversal guard); id exists;
  #   new_status %in% VALID_FEEDBACK_STATUSES; nchar(note) <= MAX_..._CHARS.
  # version: if NULL, defaults to (if (exists("APP_VERSION")) APP_VERSION else
  #   "unknown") — callers (incl skill) need NOT pass version.
  # Sets updated_at; terminal status sets resolved_* ; non-terminal clears them.
  # Appends one status_history entry {at, from, to, by, note}.
  # ATOMIC WRITE (see below). Returns structured result; never stop()s on the
  #   validation paths.
```

**Atomic, OneDrive-safe write** (this repo lives under `OneDrive - ku.lt\`):
1. Write JSON to a temp file **in the same directory** as the target
   (`paste0(target, ".tmp-", Sys.getpid())`), so the rename is intra-volume.
2. `file.rename(tmp, target)`; **check the return value** (Windows/OneDrive returns
   `FALSE` without erroring if the target is open/locked).
3. On `FALSE`, retry a small bounded number of times (sync locks are transient);
   if still failing, fall back to `file.copy(tmp, target, overwrite = TRUE)` then
   `unlink(tmp)`; if even that fails, `unlink(tmp)` and return `success = FALSE`.
4. Set `Sys.chmod(target, mode = "0600")` (the file holds the submitter email).
5. Write JSON with `jsonlite::toJSON(record, auto_unbox = TRUE, pretty = TRUE)`
   where `record$status_history` is the unnamed-list-of-named-lists from A1.

**Logging**: `feedback_storage.R` must not call `log_info/log_warning/log_error`
(they are not loaded in a bare `Rscript` context). It surfaces problems via the
returned `message` / a result attribute. (The CLAUDE.md "never use `message()`
after global.R" rule does not apply to this file because it is designed to load
**without** global.R; this is called out so a reviewer does not flag it.)

### A3. `feedback_module.R` changes

- `source("feedback_storage.R")` at module load (also added to `global.R`, see
  File table) — sourced before `feedback_module.R` (global.R line 226).
- **Reconcile loaders (single source of truth):** the existing closure
  `load_all_feedback()` is reduced to a **thin wrapper** that calls
  `list_feedback(feedback_dir = feedback_dir)` and applies the UI-only transforms
  it already does (truncate `Description` to 200 chars, column ordering). It must
  return the existing columns **plus `Status`** so the admin table and CSV export
  keep working. No second JSON parser remains.
- **Submit handler:** add `status = "open"` to the record list built on
  `submit_feedback` (feedback_module.R ~line 33) so new files are self-describing.
- **Status filter:** new `selectInput("filter_feedback_status", ...)` honored in
  the admin table (All / open / in_progress / resolved / wont_fix / duplicate).
- **Displayed-frame reactiveVal:** the admin table render stores the exact
  post-filter frame it passes to `DT::datatable` in a `reactiveVal`
  (`displayedFeedback`, camelCase per convention). Row→id mapping uses
  `displayedFeedback()[input$feedback_admin_table_rows_selected, "ID"]` with
  `req(length(sel) == 1)` and a bounds guard. (DT `rows_selected` is a 1-based
  index into the data passed to `datatable`; client-side sort/search does not
  change it — but the **filtered** frame is what must be indexed, not
  `feedback_data()`.)
- **Admin status-edit panel** (server-side gated): when a row is selected, show
  its id/subject, a `selectInput` of `VALID_FEEDBACK_STATUSES` preset to current
  status, a resolution-note `textAreaInput`, and an "Update status" button. Its
  `observeEvent` **starts with `req(is_feedback_admin())`** (server-side authz —
  conditional rendering is not sufficient), then calls
  `update_feedback_status(id, new_status, note, resolved_by = current_user$username
  %||% "admin")` (version defaulted internally). On `success = TRUE`, refresh by
  calling `feedback_data(load_all_feedback())`; show the returned `message`.
- **Submitter sidebar** (`recent_feedback_list`): add a **status badge only**,
  derived from a `switch()` on the validated enum. Do **not** render
  `resolution_note`, `resolved_by`, or history submitter-side (internal triage
  info stays admin-only).
- **Summary stats**: add open / in_progress / resolved counts.

### A4. `ui_content_sections.R` changes

- Add a `Status` column to the admin `DT` table; keep DT default `escape = TRUE`
  (do **not** set `escape = FALSE` on any feedback column).
- Add the status filter `selectInput` alongside type/priority filters.
- Add the status-edit panel container (a card shown when a row is selected) with
  the A3 inputs; inputs render only for admins (defense-in-depth on top of the
  server-side guard).
- **Escaping rule:** all rendered feedback fields (subject, description,
  resolution_note, status, resolved_by) are passed as plain-text children to
  `div()/tags$span()`, never via `HTML()` or `paste()`d into markup. The status
  badge label comes from the enum `switch()`, never the raw stored string.

## Part B — Resolver skill

`.claude/skills/resolve-feedback/SKILL.md`. Exact frontmatter (matching
`run-tests`/`launch-app`):

```yaml
---
name: resolve-feedback
description: Triage the in-app feedback queue (data/feedback), fix items, run the targeted tests, and mark each resolved/wont_fix/duplicate
disable-model-invocation: true
---
```

Manual-only (`disable-model-invocation: true`) **because the skill edits source
and mutates feedback files; it must not fire opportunistically.**

**Invocation mechanics (compliant with the global CLAUDE.md shell rules — no
`$()`, no `>`, no inline multi-line `#`):**
- All commands assume **cwd = repo root**; SKILL.md states this, and the helper
  resolves `feedback_dir` via `feedback_root()` so a wrong cwd does not silently
  read an empty queue.
- **Reading** the queue: `Rscript -e "source('feedback_storage.R');
  cat(jsonlite::toJSON(list_feedback(), auto_unbox = TRUE, na = 'null'))"` (single
  line, no redirection). Parse the JSON.
- **Writing** status: never interpolate free text into `-e`. Use the argv wrapper
  `feedback_status_cli.R` (new file, Plan 1):
  ```r
  # feedback_status_cli.R — argv: <id> <new_status> <note_file> <resolved_by>
  a <- commandArgs(trailingOnly = TRUE)
  source("feedback_storage.R")
  note <- if (length(a) >= 3 && nzchar(a[3])) paste(readLines(a[3], warn = FALSE), collapse = "\n") else ""
  res <- update_feedback_status(a[1], a[2], note = note, resolved_by = if (length(a) >= 4) a[4] else "skill")
  cat(jsonlite::toJSON(res, auto_unbox = TRUE))
  ```
  The skill writes the note to a temp file with the **Write tool** (not shell
  redirection), then runs `Rscript feedback_status_cli.R <id> <status> <note_file> skill`.
- `Rscript` is assumed on PATH (as in other project skills); fall back to the
  absolute path `C:\Program Files\R\R-4.4.1\bin\Rscript.exe` if not found.

**Workflow (checkpointed per item):**

1. **Load queue** — read `list_feedback()` and select **non-terminal** items
   (`open` **and** `in_progress`). Surface any `in_progress` first as "resume
   candidates" (orphans from a prior aborted run). Prioritize: in_progress, then
   priority critical→low, then oldest first.
2. **Mode** — offer **triage-only** (print prioritized queue + a recommended
   disposition per item, then stop) vs **fix** (continue below). Triage-only
   matches "just check the entries" with zero mutation.
3. **Pick an item** — present its full detail (subject, description, area, type).
4. **(Optional) mark `in_progress`** via the CLI wrapper.
5. **Investigate & fix** — for `bug` items invoke `systematic-debugging` first;
   for non-trivial `suggestion`/`feature` use `brainstorming`. For the regression
   test, use `test-driven-development` (write the failing test first). Implement
   the fix following repo conventions.
6. **Resolve gate** — map the item's `area` to test file(s) via the table below,
   **baseline-check** they were green before the change (so a pre-existing branch
   failure isn't misattributed — `systematic-debugging` discipline), run them, and
   confirm green. For `ui`/`other` (no targeted suite) run the full `run-tests`
   skill — do **not** silently skip the gate. A resolution note is required.

   | area | candidate test files |
   |------|----------------------|
   | workflow | `test-guided-workflow*.R`, `test-integration-workflow.R`, `test-review-step.R`, `test-connection-review.R` |
   | diagram | `test-utils.R` (node/edge builders), `test-conversion-fix.R` |
   | data | `test-data-management-module.R`, `test-export-module.R`, `test-local-storage-module.R` |
   | bayesian | `test-bayesian-network.R` |
   | risk | `test-utils.R` (risk product/classification) |
   | ui | no dedicated suite → `test-shiny-app.R`, `test-enhanced-themes.R`, else full `run-tests` |
   | performance | `test-performance-regression.R` |
   | other | maintainer picks; default to full `run-tests` |

   (Exact filenames verified against `tests/testthat/` during Plan 2; adjust the
   table to whatever exists then.)
7. **Checkpoint** — show the diff + test result (evidence, per
   `verification-before-completion`); ask the user before marking.
8. **Re-read before write** — `read_feedback(id)` immediately before writing; if
   the status changed underneath (admin edited it), abort the checkpoint and
   re-surface. Then mark via the CLI wrapper:
   `resolved` | `wont_fix` | `duplicate` (or `open` to **re-open** a wrongly
   resolved item, with `note = "reopened: <reason>"`).
9. **Do not auto-commit.** Per repo CLAUDE.md, commit only when the user asks. The
   skill states this explicitly and leaves changes staged for the user.
10. **Repeat or stop** — after each item ask whether to continue.
11. **Summary** — report resolved / deferred / reopened / skipped at the end.

The skill cross-references `run-tests`, `systematic-debugging`, `brainstorming`,
`test-driven-development`, and `verification-before-completion`.

## Testing

`tests/testthat/test-feedback-status.R`, run against a **temp `feedback_dir`
fixture** (never touches real data). The test file sources **only**
`feedback_storage.R` to prove the standalone seam (no Shiny, so `%||%` and the
no-`log_*()` rule are exercised):

- Legacy file without `status` loads as `"open"`; `status: null` and empty-string
  status also normalize to `"open"`.
- `update_feedback_status` rejects an unknown id (`success = FALSE`).
- `update_feedback_status` rejects an invalid status value (`success = FALSE`).
- `update_feedback_status` rejects an id failing `FEEDBACK_ID_PATTERN` and a
  traversal id (e.g. `"../../foo"`) — file outside `feedback_dir` is never touched.
- Note exceeding `MAX_RESOLUTION_NOTE_CHARS` is rejected.
- A valid terminal transition writes `status`, `updated_at`, `resolved_*`
  correctly; `version` defaults to `"unknown"` when `APP_VERSION` is absent.
- A reopen transition (`resolved → open`) **clears** `resolved_*` and keeps the
  prior values in `status_history`.
- Same-status update behavior is defined and asserted (records a history entry).
- `status_history` **shape** round-trips: write 0, then 1, then 2 transitions; each
  re-read yields a **list of the expected length** (not a data.frame, not a scalar).
- A file hand-edited to an unknown status string: `list_feedback` does not crash;
  `update_feedback_status` can still correct it.
- Unicode + long (near-cap) note survives JSON round-trip and the CSV
  `sanitize_excel_text` path.
- Missing `feedback_dir`: `list_feedback` returns the typed 0-row frame;
  `update_feedback_status` returns `success = FALSE` (no error).
- Atomic write: after an update the target is valid JSON (re-read succeeds) and no
  `.tmp-*` orphan remains.

## Error handling

- `update_feedback_status` validates id format/containment, id existence, status
  membership, and note length, returning `list(success, message, record)` rather
  than stopping — the UI surfaces `message`; the skill checks `success`.
- **Atomic write** (same-dir temp + checked `file.rename` + copy fallback + bounded
  retry) tolerates OneDrive/Windows transient locks and prevents half-written JSON.
- **Concurrency**: admin UI and skill may both write; last-write-wins is accepted
  for single-maintainer use, mitigated by the skill's re-read-before-write
  (step 8). Documented in SKILL.md and the module.
- The loader skips and records unparseable files (no `log_*()` in the standalone
  helper) so one bad file does not break the table.
- NULL `current_user` (dev/default mode): `resolved_by = current_user$username
  %||% "admin"`; the status-edit observer still requires `is_feedback_admin()`.

## Files touched

| File | Change |
|------|--------|
| `feedback_storage.R` | **new** — pure-R storage/status helper (own `%||%`, id validation, atomic write, no `log_*()`) |
| `feedback_status_cli.R` | **new** — argv wrapper so the skill writes status without `Rscript -e` interpolation |
| `server_modules/feedback_module.R` | source helper; thin loader wrapper (+`Status`); `status="open"` on submit; status filter; `displayedFeedback` reactiveVal; server-gated admin status-edit panel; status badges; stats |
| `ui_content_sections.R` | status column, status filter, status-edit panel, escaping rule |
| `.claude/skills/resolve-feedback/SKILL.md` | **new** — resolver workflow (Plan 2) |
| `tests/testthat/test-feedback-status.R` | **new** — storage/status tests (sources only `feedback_storage.R`) |
| `global.R` | add `source("feedback_storage.R")` (alongside the `utils.R` block, ~line 101) so it loads before `server_modules/feedback_module.R` (line 226) |

## Out of scope (possible future work)

- Ingesting `Bug_reports/*.docx` and `Feedback/*.xlsx` stakeholder files into the
  queue (different format/source).
- Notifying submitters by email when their item is resolved.
- Linking resolutions to git commit SHAs / PRs.
- Strengthening submitter ownership beyond the existing 8-char session-token
  prefix (the sidebar already uses a weak identifier; status badges inherit it).
