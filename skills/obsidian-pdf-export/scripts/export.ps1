param(
    [Parameter(Mandatory = $true)]
    [string]$Targets,

    [ValidateSet("separate", "merged")]
    [string]$Mode = "separate",

    [string]$OutputDir = "",
    [string]$OutputName = "",
    [string]$OptionsJson = "",
    [int]$TimeoutSeconds = 180
)

$ErrorActionPreference = "Stop"

$skillDir = Split-Path -Parent $PSScriptRoot
$settingsPath = Join-Path $skillDir "pdf-export-settings.json"
$settings = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json

$vault = $settings.cli.vaultPath
if (-not $vault -or -not (Test-Path -LiteralPath $vault)) {
    throw "Vault path not found: $vault"
}

# Resolve each target (exact relative path first, then recursive search by name)
$Target = @($Targets -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$items = @()
foreach ($t in $Target) {
    $candidate = Join-Path $vault ($t -replace '/', '\')
    if (Test-Path -LiteralPath $candidate) {
        $items += Get-Item -LiteralPath $candidate
    } else {
        $outDirPrefix = ($settings.cli.defaultOutputDir -replace '/', '\') + '\'
        $matches = @(Get-ChildItem -LiteralPath $vault -Recurse -Filter "*$t*" -ErrorAction SilentlyContinue | Where-Object {
            (-not $_.FullName.StartsWith((Join-Path $vault $outDirPrefix), [System.StringComparison]::OrdinalIgnoreCase)) -and
            ($_.PSIsContainer -or $_.Extension -ieq ".md")
        })
        if ($matches.Count -eq 0) {
            throw "No note or folder matching '$t' found in $vault"
        }
        if ($matches.Count -gt 1) {
            $exact = @($matches | Where-Object { $_.BaseName -ieq $t -or $_.Name -ieq $t })
            if ($exact.Count -eq 1) {
                $items += $exact[0]
            } else {
                Write-Output "MULTIPLE_MATCHES:"
                $matches | ForEach-Object { Write-Output ("- " + $_.FullName.Substring($vault.Length + 1).Replace('\', '/')) }
                exit 2
            }
        } else {
            $items += $matches[0]
        }
    }
}

$relPaths = @($items | ForEach-Object { $_.FullName.Substring($vault.Length + 1).Replace('\', '/') })
Write-Output ("Resolved: " + ($relPaths -join ", "))

# Enable plugin if missing
$cpPath = "$vault\.obsidian\community-plugins.json"
$cp = Get-Content -LiteralPath $cpPath -Raw | ConvertFrom-Json
if ($cp -notcontains "markdown-to-pdf-mobile") {
    $cp += "markdown-to-pdf-mobile"
    [System.IO.File]::WriteAllText($cpPath, ($cp | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
    Write-Output "Enabled markdown-to-pdf-mobile in community-plugins.json"
}

# Launch Obsidian detached if not running
if (-not (Get-Process -Name Obsidian -ErrorAction SilentlyContinue)) {
    Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{CommandLine='"C:\Program Files\Obsidian\Obsidian.exe"'} | Out-Null
    Write-Output "Launched Obsidian, waiting 10s..."
    Start-Sleep -Seconds 10
}

# Merge one-off options in memory (never touches pdf-export-settings.json)
$options = @{}
$settings.options.PSObject.Properties | ForEach-Object { $options[$_.Name] = $_.Value }
if ($OptionsJson) {
    $overrides = $OptionsJson | ConvertFrom-Json
    $overrides.PSObject.Properties | ForEach-Object { $options[$_.Name] = $_.Value }
}

# Merged exports always go to the root of the output dir (no subfolder per folder name)
$outDir = if ($OutputDir) {
    $OutputDir
} elseif ($items.Count -eq 1 -and $items[0].PSIsContainer -and $Mode -eq "separate") {
    "$($settings.cli.defaultOutputDir)/$($items[0].Name)"
} else {
    $settings.cli.defaultOutputDir
}

if ($items.Count -gt 1) {
    if ($Mode -ne "merged") {
        # Multi-target with separate mode: one task per note
        $tasks = @()
        for ($i = 0; $i -lt $items.Count; $i++) {
            if ($items[$i].PSIsContainer) {
                $tasks += @{
                    type       = "folder"
                    folderPath = $relPaths[$i]
                    mode       = "separate"
                    outputDir  = $outDir
                }
            } else {
                $tasks += @{
                    type       = "note"
                    notePath   = $relPaths[$i]
                    outputDir  = $outDir
                    outputName = $items[$i].BaseName
                }
            }
        }
    } else {
        # Multi-target merged: single merge task with all note paths
        $noteTargets = @()
        for ($i = 0; $i -lt $items.Count; $i++) {
            if (-not $items[$i].PSIsContainer) {
                $noteTargets += $relPaths[$i]
            }
        }
        $task = @{
            type       = "merge"
            notes      = $noteTargets
            outputDir  = $outDir
            outputName = if ($OutputName) { $OutputName } else { "Merged Notes" }
        }
        $tasks = @($task)
    }
} elseif ($items[0].PSIsContainer) {
    $task = @{
        type       = "folder"
        folderPath = $relPaths[0]
        mode       = $Mode
        outputDir  = $outDir
    }
    $tasks = @($task)
} else {
    $outName = if ($OutputName) { $OutputName } else { $items[0].BaseName }
    $task = @{
        type       = "note"
        notePath   = $relPaths[0]
        outputDir  = $outDir
        outputName = $outName
    }
    $tasks = @($task)
}

$jobId = "agent-" + (Get-Date -Format "yyyyMMdd-HHmmss")
$job = @{
    jobId      = $jobId
    openResult = $false
    options    = $options
    tasks      = $tasks
}

$json = ($job | ConvertTo-Json -Depth 10).Replace([string][char]0x00B0, '\u00b0')
$pluginDir = "$vault\.obsidian\plugins\markdown-to-pdf-mobile"
$jobPath = "$pluginDir\export-job.json"
$resultPath = "$pluginDir\export-result.json"

[System.IO.File]::WriteAllText($jobPath, $json, (New-Object System.Text.UTF8Encoding($false)))

# Trigger Obsidian via URI
$vaultParam = if ($settings.cli.vaultName) { $settings.cli.vaultName } else { (Split-Path -Leaf $vault) }
$uri = "obsidian://mobile-pdf-export?vault=$([uri]::EscapeDataString($vaultParam))&job=default"
$null = (Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{CommandLine="cmd.exe /c start `"`" `"$uri`""})

# Poll for completion: monitor export-job.json deletion and export-result.json terminal status
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 1
    $jobExists = Test-Path -LiteralPath $jobPath

    if (-not $jobExists) {
        if (Test-Path -LiteralPath $resultPath) {
            try {
                $res = Get-Content -LiteralPath $resultPath -Raw | ConvertFrom-Json
                if ($res.jobId -eq $jobId) {
                    $res | ConvertTo-Json -Depth 10
                    exit 0
                }
            } catch {}
        }
        [PSCustomObject]@{ jobId = $jobId; status = "completed" } | ConvertTo-Json -Depth 10
        exit 0
    }
    elseif (Test-Path -LiteralPath $resultPath) {
        try {
            $res = Get-Content -LiteralPath $resultPath -Raw | ConvertFrom-Json
            if ($res.jobId -eq $jobId -and $res.status -in @("completed", "partial", "failed")) {
                $res | ConvertTo-Json -Depth 10
                exit 0
            }
        } catch {}
    }
}

throw "Timeout after ${TimeoutSeconds}s waiting for job $jobId"
