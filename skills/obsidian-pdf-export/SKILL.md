---
name: obsidian-pdf-export
description: Export Obsidian Markdown notes, folders (one PDF per note by
  default), or explicitly requested merged multi-note books to PDF with the
  "Markdown to PDF Mobile" plugin on Windows, macOS, and Linux.
metadata:
  copilot-enabled-agents: opencode,codex
---

# Obsidian PDF Export

## STRICT EXECUTION RULE (READ FIRST)
Your **FIRST and ONLY tool call** for an export request MUST be running the cross-platform Python dispatcher below, passing the user's raw requested name directly to `-t`.

**FORBIDDEN before running the script:**
- Do **NOT** run `find`, `ls`, `grep`, or any file search (the script already performs a case-insensitive search across the vault).
- Do **NOT** read `pdf-export-settings.json` (the script loads it automatically).
- Do **NOT** check if Obsidian is running or edit plugin files (the script handles everything).
- Do **NOT** call `.ps1` or `.sh` directly — always call `export.py`.

## Quick Export Command (Windows, macOS & Linux)

```bash
python3 "99 - PLUGINS/Copilot/skills/obsidian-pdf-export/scripts/export.py" -t "<user requested name>"
```
*(If `python3` is not found on Windows, use `python` instead. To export multiple specific notes as separate PDFs in one shot, pass multiple `-t` arguments: `-t "Note 1" -t "Note 2"`.)*

## After Running the Script
- Default folder mode is `separate` (one PDF per note). Use `-m merged` **only** if the user explicitly asked for a single merged PDF or book.
- If the script outputs `MULTIPLE_MATCHES:`, ask the user which one they meant or re-run with the exact path.
- Otherwise, report the generated PDF path(s) from `tasks[].outputs`.

---

This skill directly handles:
- **1 single Markdown note** (`.md`) → 1 PDF
- **1 folder** → separate PDFs (one per note, default)

**NEVER write custom Python/PowerShell/Bash scripts or `export-job.json` manually.** Always use `export.py`.

**Custom settings / Permanent defaults / Merged books:** ONLY if the user explicitly asks for custom PDF options (theme, orientation, margins, font, TOC, headers/footnotes, output folder, etc.), wants to inspect/change permanent defaults, or asks for a merged book, read `SUPPLEMENT.md` (sibling file in the same folder as this `SKILL.md`) before running the script.
