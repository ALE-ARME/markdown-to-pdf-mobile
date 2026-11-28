# Obsidian PDF Export — Custom Settings & Defaults

## 0. Special characters in the target (°, à, è, é, etc.)

On Windows, non-ASCII characters in `-t` (folder/note names with `°`, accented letters, `—`, etc.) get corrupted on the way from the shell to `export.py` to PowerShell 5.1, which decodes arguments as ANSI. The result is a failed match: `No note or folder matching '...2?ANNO...' found`.

**Fix (verified):** do not pass the accented target through the normal command line. Instead, spawn PowerShell from Python with `-X utf8`, so the target travels through `subprocess.run` as Unicode and arrives intact:

```bash
python -X utf8 -c "import subprocess,sys; r=subprocess.run(['powershell','-ExecutionPolicy','Bypass','-File',r'99 - PLUGINS\Copilot\skills\obsidian-pdf-export\scripts\export.ps1','-Target',sys.argv[1],'-Mode','merged','-OutputName','Nome PDF'])" "20s - UNIVERSITY/21 - MATERIE/2°ANNO/Basile/Basile NOTES"
```

- Pass the **full relative path** with the real character (`2°ANNO`), not a mangled placeholder. The script resolves exact paths first and only falls back to name search.
- Add `-Mode merged` only when the user asked for a single merged PDF; omit for default separate export.
- Add `-OutputName "..."` only when a custom merged filename is needed.
- If the character still breaks, build it in ASCII inside the Python string with `chr(0xB0)` (`°`) or `[char]0x00B0` in PowerShell; never paste accented literals into a `.ps1` source file.
- Affected characters: `°` (folder names like `2°ANNO`), à è é ì ò ù, `€`, `—`, `«»`.

**Diagnostics:** if the export fails with `Resolved: ... 2?ANNO ...` (question mark in the echoed path), the argument was corrupted before reaching PowerShell — switch to the command above. The correct path shows the real `°` in the `Resolved:` line.

## 1. Temporary Overrides vs Permanent Defaults
- **One-off overrides (DEFAULT):** Pass only the changed keys via `-o` (Linux) or `-OptionsJson` (Windows). **Do NOT modify `pdf-export-settings.json`.**
- **Permanent default changes:** Read and update `pdf-export-settings.json` **only** when the user explicitly asks to change defaults permanently (e.g. *"save as default"*, *"from now on use..."*).

## 2. Script Flags
- **Linux (`export.sh`):** `-t <target>`, `-m separate|merged`, `-d <outputDir>`, `-n <outputName>`, `-o '<json>'`, `-T <timeoutSeconds>`
- **Windows (`export.ps1`):** `-Target`, `-Mode`, `-OutputDir`, `-OutputName`, `-OptionsJson`, `-TimeoutSeconds`

### Examples
```bash
# Linux: merged folder with dark theme & landscape
bash "99 - PLUGINS/Copilot/skills/obsidian-pdf-export/scripts/export.sh" -t "Anatomia" -m "merged" -o '{"pdfTheme":"dark","pageOrientation":"landscape"}'
```
```powershell
# Windows: narrow margins & no title
powershell -ExecutionPolicy Bypass -File "99 - PLUGINS/Copilot/skills/obsidian-pdf-export/scripts/export.ps1" -Target "Appunti" -OptionsJson '{"marginPreset":"narrow","showTitle":false}'
```

## 3. Available `options` Keys (in `pdf-export-settings.json`)
- `pdfTheme`: `"css"` | `"light"` | `"dark"`
- `pageSize`: `"a4"` | `"letter"` | `"a5"`
- `pageOrientation`: `"portrait"` | `"landscape"`
- `autoLandscapeWidePages`: `true` | `false`
- `marginPreset`: `"normal"` | `"narrow"` | `"wide"` | `"none"` | `"custom"`
- `customMarginMm`: number (e.g. `15`)
- `contentScale`: number (e.g. `100`)
- `fontFamily`: `"obsidian"` | `"sans"` | `"serif"` | `"mono"` | `"custom"`
- `customFontPath`: string
- `showTitle`, `showFrontmatter`, `showHeader`, `showFootnote`: `true` | `false`
- `headerTemplate`, `footnoteTemplate`: string (supports `{title}`, `{date}`, `{time}`)
- `headerDateFormat`, `headerTimeFormat`, `footnoteDateFormat`, `footnoteTimeFormat`: string
- `includeBookmarks`, `includeTocPage`, `enableClickableLinks`, `optimizeImages`: `true` | `false`
- `bookmarkHeadingLevels`: array (e.g. `[1,2,3,4,5,6]`)
