# Feedback Status Tracking & Resolver Skill — Design

**Date:** 2026-05-31 (revised 2026-06-01 after two multi-angle review rounds)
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

## Decisions

From brainstorming:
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
  green (add a regression test for bugs) **and** a resolution note is required —
  *except* `wont_fix`/`duplicate` with no code change, which require only a note.
- **Write-path:** a shared pure-R helper (`feedback_storage.R`) used by both the
  Shiny UI and the skill.

From review rounds (revised decisions):
- **Audit trail = flat `resolution_log` string** (newline-separated human-readable
  lines), not a structured array — avoids the `auto_unbox` array-shape hazard and
  keeps records flat. (Supersedes the earlier "keep structured `status_history`".)
- **Submitter visibility via `localStorage`** — the session-token filter resets
  each session, so it cannot show a returning user their resolved items; we track
  submitted ids in the browser instead, via a small dedicated named-handler pair
  (following the same pattern as the existing named handlers in
  `local_storage_module`/`deep-ocean-interactions.js`, *not* the bowtie-data
  autosave keys, which are unrelated).
- **Lean skill v1** — triage-only mode + checkpointed fix + baseline-check +
  resolve gate. Re-open is just "set status back to `open`" (no special ceremony);
  no dedicated `in_progress`-resume surfacing in v1 (orphans still appear in the
  non-terminal queue).
- **Out of scope:** ingesting `Bug_reports/*.docx` / `Feedback/*.xlsx`; email
  notification; commit/PR linking.

## Build sequence (decomposition)

Three sequential plans, each independently verifiable:

- **Plan 1a — storage core:** `feedback_storage.R` + `feedback_status_cli.R` +
  `tests/testthat/test-feedback-status.R`. **Acceptance:** the test file sources
  **only** `feedback_storage.R` (no Shiny), and a `Rscript feedback_status_cli.R …`
  invocation works from repo root with no Shiny loaded. This proves the standalone
  seam (`%||%`, `feedback_root()`, `APP_VERSION` default, atomic write) before any
  UI work.
- **Plan 1b — Shiny wiring:** `feedback_module.R` + `ui_content_sections.R` +
  `global.R` changes (status column/filter, admin status-edit panel, badges,
  localStorage submitter loop). Builds on the proven 1a foundation.
- **Plan 2 — resolver skill:** `.claude/skills/resolve-feedback/SKILL.md`, written
  only after 1a's Rscript seam is verified.

## Architecture

```
              ┌────────────────────────────┐
              │ feedback_storage.R (pure R) │   single source of truth
              │  own %||% ; feedback_root() │   - NO Shiny dependency
              │  VALID_FEEDBACK_STATUSES    │   - NO log_*(); returns messages
              │  jsonlite:: (namespaced)    │   - id validated; atomic rename
              │  list_feedback()  (flat df) │   - independently testable (1a)
              │  read_feedback()  (full)    │
              │  update_feedback_status()   │
              └─────┬───────────────────┬────┘
        sourced by  │                   │ sourced by
   ┌────────────────┴───────┐    ┌──────┴───────────────────┐
   │ server_modules/        │    │ feedback_status_cli.R     │  argv wrapper
   │ feedback_module.R (1b) │    │  Rscript <id> <status>    │  (no -e interp;
   │  - thin load wrapper   │    │  <note_file> <resolved_by>│   note via temp
   │  - admin status panel  │    └──────┬────────────────────┘   file written
   │    (server-side gated, │           │ invoked by              with Write tool)
   │     stale-write guard) │    ┌──────┴───────────────────────┐
   │  - status badges       │    │ .claude/skills/resolve-feedback│ (Plan 2)
   │  - localStorage submit  │    │ /SKILL.md (manual invocation)  │
   └───────────┬────────────┘    └────────────────────────────────┘
               │ renders
   ┌───────────┴────────────┐
   │ ui_content_sections.R   │              data/feedback/*.json
   │  (1b): Status col+filter│  ◄──── read/write ────►  (one file/entry)
   │  status-edit panel      │
   └─────────────────────────┘
```

## Part A — App extension (status tracking)

### A1. Schema additions

Each feedback JSON gains these fields (all optional for backward compatibility;
a file missing `status` is treated as `"open"`). All fields are **flat scalars or
a single string** — no nested arrays:

| Field | Type | Default | Meaning |
|-------|------|---------|---------|
| `status` | string enum | `"open"` | open / in_progress / resolved / wont_fix / duplicate |
| `resolution_note` | string | `""` | Current resolution/dismissal note (≤ 4000 chars) |
| `resolved_version` | string | `""` | App version at resolution time |
| `resolved_at` | string | `""` | Timestamp `YYYY-MM-DD HH:MM:SS` |
| `resolved_by` | string | `""` | Admin username or `"skill"` |
| `updated_at` | string | `""` | Timestamp of last status change |
| `resolution_log` | string | `""` | Append-only audit log, one line per transition: `"<ts> <by>: <from>→<to> (<note>)"`, newline-separated |

Schema notes:
- **`resolution_log`** is a plain string; each transition appends one line. No
  array serialization, no `simplifyVector` concerns.
- **Reopen semantics**: a transition into a non-terminal state (`open`/
  `in_progress`) **clears** `resolved_at`/`resolved_version`/`resolved_by`/
  `resolution_note` (the line stays in `resolution_log`). A terminal transition
  (`resolved`/`wont_fix`/`duplicate`) sets them.
- **Same-status update** (e.g. `open → open`) is permitted and still appends a
  `resolution_log` line and bumps `updated_at`.
- **New submissions write `status = "open"`** explicitly so files are
  self-describing; the read-time default only covers the 4 legacy test files.

### A2. `feedback_storage.R` (new, pure R — no Shiny, no global state)

```r
`%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a   # self-contained

VALID_FEEDBACK_STATUSES    <- c("open", "in_progress", "resolved", "wont_fix", "duplicate")
TERMINAL_FEEDBACK_STATUSES <- c("resolved", "wont_fix", "duplicate")
FEEDBACK_ID_PATTERN        <- "^FB-[0-9]{8}-[0-9]{6}-[0-9]{4}$"   # matches generator (module L34)
MAX_RESOLUTION_NOTE_CHARS  <- 4000

feedback_root <- function() {
  env <- Sys.getenv("BOWTIE_APP_ROOT", "")
  if (nzchar(env) && dir.exists(env)) return(normalizePath(env))
  cur <- normalizePath(getwd(), mustWork = FALSE)         # repo-marker walk
  for (i in 0:5) {
    if (file.exists(file.path(cur, "global.R")) &&
        file.exists(file.path(cur, "app.R"))) return(cur)
    parent <- dirname(cur); if (identical(parent, cur)) break; cur <- parent
  }
  normalizePath(getwd(), mustWork = FALSE)                # fallback
}
feedback_dir_default <- function() file.path(feedback_root(), "data", "feedback")
```

Functions (all jsonlite calls **namespaced** — `jsonlite::fromJSON/toJSON`; the
file must **not** `library(jsonlite)`; jsonlite is already a hard app dependency):

```
list_feedback(status = NULL, feedback_dir = feedback_dir_default())
  # → FLAT data.frame, one row per entry, with EXACTLY these columns in order:
  #   ID, Timestamp, Type, Area, Priority, Status, Subject, Description, Email,
  #   Version, Resolution_Note, Resolved_By, Resolved_At, Resolved_Version
  #   (title-case to match the existing admin frame; Description NOT truncated —
  #    the UI wrapper truncates). resolution_log is NOT a column (full record only).
  # Returns a TYPED 0-row frame with all columns when dir missing/empty
  #   (never bare data.frame()). Missing/empty/NA status → "open".
  # Optional status filter. Unparseable files skipped (count in a result attr).

read_feedback(id, feedback_dir = feedback_dir_default())
  # → full record as a list (incl resolution_log), or NULL if not found / id
  #   fails FEEDBACK_ID_PATTERN. Default jsonlite::fromJSON parse is fine
  #   (all-flat record → scalars come back as length-1 atomic vectors).

update_feedback_status(id, new_status, note = "", resolved_by = "",
                       version = NULL, feedback_dir = feedback_dir_default())
  # → list(success = TRUE/FALSE, message = ..., record = ...)
  # Validates: id matches FEEDBACK_ID_PATTERN; id exists; new_status %in%
  #   VALID_FEEDBACK_STATUSES; nchar(note) <= MAX_RESOLUTION_NOTE_CHARS.
  # version: NULL → (if (exists("APP_VERSION")) APP_VERSION else "unknown")
  #   — callers (incl skill) need NOT pass version.
  # Sets updated_at; terminal status sets resolved_* ; non-terminal clears them.
  # Appends one resolution_log line. ATOMIC WRITE (below). Never stop()s on
  #   validation paths — returns structured result.
```

**Atomic write** (the repo lives under `OneDrive - ku.lt\`, where the sync client
transiently locks files):
1. Write JSON to a temp file **in the same directory** as the target
   (`tempfile(tmpdir = feedback_dir, fileext = ".json.tmp")`) so the rename is
   intra-volume.
2. `ok <- file.rename(tmp, target)` and **check `ok`** (Windows/OneDrive returns
   `FALSE` without erroring if the target is locked).
3. On `!ok`: `unlink(tmp)` and return `list(success = FALSE, message =
   "Could not write feedback file (locked?); try again.")`. (No `file.copy`
   fallback — it is not atomic and would defeat the guarantee. A retry is the
   caller's choice.)
4. Write with `jsonlite::toJSON(record, auto_unbox = TRUE, pretty = TRUE)`.

(Dropped from an earlier draft: `Sys.chmod(0600)` — verified a no-op for
confidentiality on Windows/NTFS, and the dir is cloud-synced regardless. The
`normalizePath` containment check is optional belt-and-suspenders; the
`FEEDBACK_ID_PATTERN` regex already makes a traversal id impossible.)

**Logging**: `feedback_storage.R` must not call `log_*()` (not loaded in a bare
`Rscript` context); it surfaces problems via the returned `message`. (The
CLAUDE.md "never `message()` after global.R" rule does not apply — this file is
designed to load without global.R.)

### A3. `feedback_module.R` changes (Plan 1b)

All new observers/reactives are added **inside the existing
`feedback_module_server()` function body**, so `is_feedback_admin()`,
`current_user`, `feedback_dir`, and `feedback_data` are in lexical scope.

- `source("feedback_storage.R")` added to `global.R` (see File table); the module
  uses `feedback_dir_default()` as its dir (replacing the cwd-relative
  `"data/feedback"`) so UI and CLI always agree.
- **Single loader:** the existing closure `load_all_feedback()` becomes a thin
  wrapper over `list_feedback(feedback_dir = feedback_dir)` that applies UI-only
  transforms (truncate `Description` to 200 chars; column order/labels already
  match the pinned contract). No second JSON parser remains.
- **Submit handler:** add `status = "open"` to the record built on
  `submit_feedback` (module ~L33). On submit success, push the new `FB-id` to the
  browser via the `local_storage_module` (see localStorage loop below).
- **Status filter:** new `selectInput("filter_feedback_status", …)` honored in the
  admin table; the DT `order`/`columnDefs` indices are updated for the inserted
  `Status` column (column index 5, 0-based, per the pinned order).
- **Displayed-frame reactiveVal:** the admin render stores the exact post-filter
  frame it passes to `DT::datatable` in `displayedFeedback` (camelCase). Row→id:
  `displayedFeedback()[input$feedback_admin_table_rows_selected, "ID"]` with
  `req(length(sel) == 1)` + bounds guard.
- **Admin status-edit panel** (server-gated): on row select, show id/subject, a
  `selectInput` of `VALID_FEEDBACK_STATUSES` (preset to current), a note
  `textAreaInput`, and an "Update status" button. Its `observeEvent`:
  1. `req(is_feedback_admin())` — **server-side** authz (render-gating alone is
     insufficient).
  2. **Stale-write guard (symmetric with the skill):** `read_feedback(id)` and
     compare its status to the status captured when the row was selected; if they
     differ, abort with "Item changed externally (now: <status>); refresh and
     re-review."
  3. Else call `update_feedback_status(id, new_status, note,
     resolved_by = current_user$username %||% "admin")` (version defaulted).
  4. On `success`: `feedback_data(load_all_feedback())`, clear the DT selection
     (`DT::dataTableProxy` → `selectRows(NULL)`), collapse the panel, and show the
     returned `message` as a notification.
- **Submitter sidebar** (`recent_feedback_list`): show a **status badge only**
  (from a `switch()` on the validated enum) — never `resolution_note`/
  `resolved_by`/log. Filter items by **localStorage ids** (below), not session
  token.
- **localStorage submitter loop:** add a small named-handler pair in the
  feedback JS (same pattern as the existing named custom-message handlers):
  - On submit success, server `sendCustomMessage("feedback_store_id", id)`; JS
    appends `id` to a `bowtie_feedback_ids` JSON array in `localStorage`.
  - On session start, JS reads `bowtie_feedback_ids` and
    `Shiny.setInputValue("feedback_my_ids", ids)`; the sidebar renders status
    badges for items whose id is in `input$feedback_my_ids`.
  Survives reconnects, so a returning user sees "Resolved". (Weak identifier —
  only this browser's own ids — which is fine for a courtesy status view; the
  legacy `session_id` filter is retained only as a same-session fallback.)
- **Summary stats:** add open / in_progress / resolved counts.

### A4. `ui_content_sections.R` changes (Plan 1b)

- Add a `Status` column to the admin `DT`; keep DT default `escape = TRUE`
  (never set `escape = FALSE` on a feedback column).
- Add the status filter `selectInput` beside type/priority.
- Add the status-edit panel card (rendered on row select; inputs admin-gated in UI
  as defense-in-depth on top of the server guard).
- Render an explicit "No feedback matches these filters" placeholder when the
  post-filter frame is empty (instead of a blank `NULL`).
- **Escaping rule:** all rendered feedback fields (subject, description,
  resolution_note, status, resolved_by) are passed as plain-text children to
  `div()/tags$span()`, never via `HTML()`/`paste()`d markup. Badge labels come
  from the enum `switch()`, never the raw stored string.

## Part B — Resolver skill (Plan 2, lean v1)

`.claude/skills/resolve-feedback/SKILL.md`. Exact frontmatter (matching
`run-tests`/`launch-app`):

```yaml
---
name: resolve-feedback
description: Triage the in-app feedback queue (data/feedback), fix items, run the targeted tests, and mark each resolved/wont_fix/duplicate
disable-model-invocation: true
---
```

Manual-only **because the skill edits source and mutates feedback files; it must
not fire opportunistically.**

**Invocation mechanics (compliant with the global CLAUDE.md shell rules — no
`$()`, no `>`, no inline multi-line `#`):**
- All commands assume **cwd = repo root** (hard precondition; the CLI asserts
  `if (!file.exists("feedback_storage.R")) stop(...)` so a wrong cwd fails loudly,
  not silently). `feedback_root()` additionally makes the *data dir* resolution
  robust for the Shiny process.
- **Read** the queue (single line, no redirection):
  `Rscript -e "source('feedback_storage.R'); cat(jsonlite::toJSON(list_feedback(), auto_unbox = TRUE, na = 'null'))"`.
- **Write** status via the argv wrapper `feedback_status_cli.R` (Plan 1a) — never
  interpolate free text into `-e`:
  ```r
  # feedback_status_cli.R — argv: <id> <new_status> <note_file> <resolved_by>
  if (!file.exists("feedback_storage.R")) stop("run from repo root")
  a <- commandArgs(trailingOnly = TRUE)
  source("feedback_storage.R")
  note <- if (length(a) >= 3 && nzchar(a[3])) paste(readLines(a[3], warn = FALSE), collapse = "\n") else ""
  res <- update_feedback_status(a[1], a[2], note = note,
                                resolved_by = if (length(a) >= 4) a[4] else "skill")
  cat(jsonlite::toJSON(res, auto_unbox = TRUE))
  ```
  The skill writes the note to a temp file with the **Write tool**, then runs
  `Rscript feedback_status_cli.R <id> <status> <note_file> skill`. (Args after the
  script name reach `commandArgs` verbatim — a leading-dash id is captured intact
  and then rejected by the regex; verified.)
- `Rscript` assumed on PATH; fall back to
  `C:\Program Files\R\R-4.4.1\bin\Rscript.exe` if absent.

**Workflow (checkpointed per item):**
1. **Load queue** — read `list_feedback()`, select **non-terminal** items
   (`open` + `in_progress`). Prioritize: priority critical→low, then oldest first.
   (Orphaned `in_progress` items simply appear in this list — no special ceremony.)
2. **Mode** — offer **triage-only** (print prioritized queue + a recommended
   disposition per item, then stop; zero mutation) vs **fix** (continue below).
3. **Pick an item** — present full detail (subject, description, area, type).
4. **(Optional) mark `in_progress`** via the CLI wrapper.
5. **Investigate & fix** — for `bug` items invoke `systematic-debugging` first;
   for non-trivial `suggestion`/`feature` use `brainstorming`; write the
   regression test first via `test-driven-development`. Implement per repo
   conventions.
6. **Resolve gate** — map `area` to test file(s) via the table below,
   **baseline-check** they were green before the change (so a pre-existing branch
   failure isn't misattributed), run them, confirm green. For `ui`/`other` (no
   targeted suite) run the full `run-tests` skill — do **not** silently skip.
   A resolution note is required. **Exception:** `wont_fix`/`duplicate` with no
   code change require only a note (no test run).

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

   (Filenames verified against `tests/testthat/` as of 2026-06-01; the skill
   re-checks at run time and falls back to full `run-tests` on a miss.)
7. **Checkpoint** — show the diff + test result (evidence, per
   `verification-before-completion`); ask the user before marking.
8. **Re-read before write** — `read_feedback(id)` immediately before writing; if
   the status changed underneath, abort and re-surface. Then mark via the CLI:
   `resolved` | `wont_fix` | `duplicate`. **Re-open** a wrongly-resolved item is
   just `update_feedback_status(id, "open", note = "reopened: <reason>")` — no
   special path.
9. **Do not auto-commit** (repo CLAUDE.md: commit only when asked); leave changes
   staged. Stated explicitly in SKILL.md.
10. **Repeat or stop** — after each item ask whether to continue.
11. **Summary** — resolved / deferred / reopened / skipped.

Cross-references: `run-tests`, `systematic-debugging`, `brainstorming`,
`test-driven-development`, `verification-before-completion`.

## Testing

`tests/testthat/test-feedback-status.R`, against a **temp `feedback_dir`
fixture**, sourcing **only** `feedback_storage.R` (proves the standalone seam — no
Shiny, so `%||%`, the no-`log_*()` rule, and namespaced jsonlite are exercised;
`requireNamespace("jsonlite")` in setup):

- Legacy file without `status` loads as `"open"`; `status: null`, `""`, and `NA`
  also normalize to `"open"`.
- `update_feedback_status` rejects: unknown id; id failing `FEEDBACK_ID_PATTERN`
  (incl a traversal id like `"../../foo"` — no file outside `feedback_dir`
  touched); invalid status value; note exceeding `MAX_RESOLUTION_NOTE_CHARS`
  (each `success = FALSE`).
- A terminal transition writes `status`/`updated_at`/`resolved_*` correctly;
  `version` defaults to `"unknown"` when `APP_VERSION` is absent.
- A reopen (`resolved → open`) **clears** `resolved_*` and keeps the prior line in
  `resolution_log`.
- Same-status update appends a `resolution_log` line and bumps `updated_at`.
- `resolution_log` accumulates one line per transition (assert line count after
  0/1/2 transitions — plain string, no shape hazard).
- A file hand-edited to an unknown status string: `list_feedback` doesn't crash;
  `update_feedback_status` can still correct it.
- Unicode + near-cap note survives JSON round-trip and the CSV
  `sanitize_excel_text` path (resolution fields ARE in the exported frame).
- Missing `feedback_dir`: `list_feedback` returns the typed 0-row frame;
  `update_feedback_status` returns `success = FALSE` (no error).
- Atomic write: after an update the target is valid JSON (re-read succeeds) and no
  `*.json.tmp` orphan remains.

## Error handling

- `update_feedback_status` validates id format, existence, status membership, note
  length → `list(success, message, record)`; never `stop()`s on those paths.
- **Atomic write** (same-dir temp + checked `file.rename`) tolerates OneDrive
  locks by failing cleanly (`success = FALSE`) rather than corrupting the file.
- **Concurrency**: admin UI and skill may both write; last-write-wins, mitigated
  **symmetrically** — both the skill (Part B step 8) and the admin observer (A3)
  re-read and abort on an external change. Documented in SKILL.md and the module.
- The loader skips unparseable files (no `log_*()` in the helper) so one bad file
  doesn't break the table.
- NULL `current_user` (dev/default mode): `resolved_by = current_user$username
  %||% "admin"`; the status-edit observer still requires `is_feedback_admin()`.

## Files touched

| File | Plan | Change |
|------|------|--------|
| `feedback_storage.R` | 1a | **new** — pure-R helper (own `%||%`, `feedback_root()`, id validation, atomic rename, namespaced jsonlite, no `log_*()`) |
| `feedback_status_cli.R` | 1a | **new** — argv wrapper; note via temp file (no `Rscript -e` interpolation) |
| `tests/testthat/test-feedback-status.R` | 1a | **new** — sources only `feedback_storage.R`; temp-dir fixture |
| `server_modules/feedback_module.R` | 1b | thin loader wrapper (+`Status`/resolution cols); `status="open"` + localStorage push on submit; status filter; `displayedFeedback`; server-gated admin status-edit panel with stale-write guard; status badges; stats |
| `ui_content_sections.R` | 1b | status column, status filter, status-edit panel, empty-filter placeholder, escaping rule |
| `global.R` | 1b | add `source("feedback_storage.R")` (by the `utils.R` block, ~L101) so it loads before `feedback_module.R` (L226) |
| `www/js/deep-ocean-interactions.js` (or feedback JS) | 1b | named handler `feedback_store_id` (append id to `bowtie_feedback_ids` localStorage array) + on-load read → `Shiny.setInputValue("feedback_my_ids", …)` |
| `.claude/skills/resolve-feedback/SKILL.md` | 2 | **new** — lean-v1 resolver workflow |

## Out of scope (possible future work)

- Ingesting `Bug_reports/*.docx` and `Feedback/*.xlsx` stakeholder files.
- Email notification to submitters on resolution.
- Linking resolutions to git commit SHAs / PRs.
- `in_progress`-resume surfacing and a dedicated re-open ceremony (deferred from
  the lean v1 skill).
- A file-watcher / `reactivePoll` auto-refresh of the admin table (v1 relies on the
  manual Refresh button + the stale-write guard).
