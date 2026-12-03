---
name: resolve-feedback
description: Use when the user wants to triage, address, work through, or resolve the in-app feedback queue (data/feedback/*.json) — open bug reports, suggestions, and feature requests submitted through the app's Feedback tab — fixing items and marking each resolved / wont_fix / duplicate.
disable-model-invocation: true
---

# Resolve Feedback

Work through the app's feedback queue: read open items, fix them, and write the
status back so the app (and the original submitter) sees them as resolved.

Feedback lives as one JSON file per item in `data/feedback/`. The storage layer
(`feedback_storage.R`) and a CLI wrapper (`feedback_status_cli.R`) are the only
supported way to read/write status — never hand-edit the JSON.

**Manual-only skill:** it edits source code and mutates feedback files, so it must
be invoked deliberately, never opportunistically.

## Mechanics (all commands assume cwd = repo root)

**Read the queue** (single line, no redirection):

```bash
Rscript -e "source('feedback_storage.R'); cat(jsonlite::toJSON(list_feedback(), auto_unbox = TRUE, na = 'null'))"
```

This returns every item as a row-record JSON array with columns `ID, Timestamp,
Type, Area, Priority, Status, Subject, Description, Email, Version,
Resolution_Note, Resolved_By, Resolved_At, Resolved_Version`.

**Write a status** — never interpolate the note into `Rscript -e` (the global
shell rules forbid `$()`, `>`, inline `#`, and a free-text note may contain any of
them). Use the CLI wrapper, passing the note via a temp file written with the
**Write tool** (not shell redirection):

1. Write the resolution note to a temp file, e.g. `note.txt`.
2. Run: `Rscript feedback_status_cli.R <id> <new_status> note.txt <your-handle>`

`<new_status>` is one of `open`, `in_progress`, `resolved`, `wont_fix`,
`duplicate`. The CLI prints `{"success":true,...}` and exits 0 on success, or
`{"success":false,...}` and exits non-zero on failure — **check the exit code**.
If `Rscript` is not on PATH, use `C:\Program Files\R\R-4.4.1\bin\Rscript.exe`.

## Workflow

1. **Load the queue.** Read it (above) and select the **non-terminal** items —
   `status` of `open` or `in_progress`. (`in_progress` items are leftovers from a
   prior run; they simply appear in the list.) Prioritize: critical → high →
   medium → low, then oldest first.

2. **Pick a mode.** Ask the user:
   - **Triage only** — print the prioritized queue with a one-line recommended
     disposition per item, then stop. Zero changes. (This is the right answer to
     "just check the feedback".)
   - **Fix** — continue below, one item at a time.

3. **Pick one item** and show its full detail (subject, description, area, type,
   priority).

4. **(Optional) mark it `in_progress`** via the CLI, so an interrupted run leaves
   a breadcrumb.

5. **Investigate and fix.**
   - For a **bug**: **REQUIRED** — use superpowers:systematic-debugging to find the
     root cause before changing anything.
   - For a non-trivial **suggestion/feature**: use superpowers:brainstorming first.
   - Write a regression test **before** the fix using
     superpowers:test-driven-development.
   - Implement the fix following the repo's conventions.

6. **Resolve gate.** Map the item's `area` to its test file(s) using the table
   below, confirm those test(s) were green **before** your change (baseline — so a
   pre-existing branch failure isn't blamed on you), then run them and confirm
   green. A resolution note is **required**.
   - For an area with **no targeted suite** (`ui`, `other`), run the full suite via
     the run-tests skill — do **not** silently skip the gate.
   - **Exception:** `wont_fix` / `duplicate` with **no code change** need only a
     resolution note (and, for a duplicate, the canonical id) — no test run.

   | area | candidate test files (`tests/testthat/`) |
   |------|-------------------------------------------|
   | workflow | `test-guided-workflow*.R`, `test-integration-workflow.R`, `test-review-step.R`, `test-connection-review.R` |
   | diagram | `test-utils.R` (node/edge builders), `test-conversion-fix.R` |
   | data | `test-data-management-module.R`, `test-export-module.R`, `test-local-storage-module.R` |
   | bayesian | `test-bayesian-network.R` |
   | risk | `test-utils.R` (risk product/classification) |
   | ui | no dedicated suite → `test-shiny-app.R`, `test-enhanced-themes.R`, else full run-tests |
   | performance | `test-performance-regression.R` |
   | other | maintainer picks; default to full run-tests |

   Run one file with: `Rscript -e "testthat::test_file('tests/testthat/<file>.R')"`.
   If a listed file no longer exists, fall back to the full run-tests skill.

7. **Checkpoint.** Show the diff and the test result as evidence (per
   superpowers:verification-before-completion), then **ask the user** before
   marking. Do not mark on your own judgement.

8. **Re-read before writing.** Immediately before writing, re-read the item
   (`Rscript -e "source('feedback_storage.R'); print(read_feedback('<id>'))"`); if
   its status changed underneath you (an admin edited it in the app), abort and
   re-surface rather than clobbering. Then write the status via the CLI:
   `resolved` (fixed), `wont_fix` (won't address — say why), or `duplicate` (note
   the canonical id). To **re-open** a wrongly-resolved item, just set it back to
   `open` with a note explaining why — there is no separate mechanism.

9. **Do not auto-commit.** Per the repo's CLAUDE.md, commit only when the user
   asks. Leave the code changes staged and tell the user what's ready.

10. **Repeat or stop.** After each item, ask whether to continue to the next.

11. **Summary.** At the end, report what was resolved / dismissed / re-opened /
    deferred.

## Notes

- **OneDrive caveat:** this repo is in a OneDrive-synced folder. If a git/Rscript
  command fails with `mmap failed: Invalid argument`, the `.git` packs were
  dehydrated — see the project memory `onedrive-git-mmap-failure` to recover.
- Status changes made here are immediately visible in the app's admin "All
  Feedback" table and, for the original submitter, as a status badge on their item
  (the app tracks submitted ids in the browser's localStorage).
