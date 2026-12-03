<#
    Script:      DesktopShortcuts_Remediation.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-03
    Description: Creates or updates the shortcuts in $Shortcuts on the Public Desktop
                 (Ensure = "Present") or removes them (Ensure = "Absent").
                 Shortcuts whose target is not installed are skipped, so no broken shortcuts are created.
#>

# ==============================
# Parameters
# ==============================

# Shortcuts on the Public Desktop. Must be the same in both scripts.
#   Name         = file name without .lnk
#   TargetPath   = program to start, environment variables allowed
#   Arguments    = optional, for example a URL or shell:AppsFolder\<AppUserModelID>
#   IconLocation = optional, "<file>,<index>", empty = icon of the target
#   Ensure       = "Present" to create, "Absent" to remove
$Shortcuts = @(
    @{
        Name         = "PuTTY"
        TargetPath   = "%ProgramFiles%\PuTTY\putty.exe"
        Arguments    = ""
        IconLocation = ""
        Ensure       = "Present"
    }
    @{
        Name         = "Calculator"
        TargetPath   = "%SystemRoot%\explorer.exe"
        Arguments    = "shell:AppsFolder\Microsoft.WindowsCalculator_8wekyb3d8bbwe!App"
        IconLocation = ""
        Ensure       = "Present"
    }
    @{
        Name         = "headsinthecloud.blog"
        TargetPath   = "%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe"
        Arguments    = "https://headsinthecloud.blog"
        IconLocation = ""
        Ensure       = "Present"
    }
)

# $true = skip shortcuts whose target doesn't exist on the device (app not installed)
$SkipIfTargetMissing = $true

# ==============================
# Remediation Logic
# ==============================

$PublicDesktop = [Environment]::GetFolderPath("CommonDesktopDirectory")
$Shell         = New-Object -ComObject WScript.Shell
$Done          = @()
$Failed        = @()

foreach ($Entry in $Shortcuts) {
    $LnkPath = Join-Path -Path $PublicDesktop -ChildPath "$($Entry.Name).lnk"

    try {
        # Step 1: Remove absent shortcuts
        if ($Entry.Ensure -eq "Absent") {
            if (Test-Path -LiteralPath $LnkPath) {
                Remove-Item -LiteralPath $LnkPath -Force -ErrorAction Stop
                $Done += "$($Entry.Name) removed"
            }
            continue
        }

        # Step 2: Skip shortcuts whose target is not installed
        $Target = [Environment]::ExpandEnvironmentVariables($Entry.TargetPath)
        if ($SkipIfTargetMissing -and -not (Test-Path -LiteralPath $Target)) {
            $Done += "$($Entry.Name) skipped, target not found"
            continue
        }

        # Step 3: Create or overwrite the shortcut
        $Lnk = $Shell.CreateShortcut($LnkPath)
        $Lnk.TargetPath       = $Target
        $Lnk.Arguments        = "$($Entry.Arguments)"
        $Lnk.WorkingDirectory = Split-Path -Path $Target -Parent
        if (-not [string]::IsNullOrWhiteSpace($Entry.IconLocation)) {
            $Lnk.IconLocation = [Environment]::ExpandEnvironmentVariables($Entry.IconLocation)
        }
        $Lnk.Save()

        # Step 4: Verify
        if (-not (Test-Path -LiteralPath $LnkPath)) {
            throw "shortcut not found after save"
        }
        $Done += "$($Entry.Name) created"
    }
    catch {
        $Failed += "$($Entry.Name): $($_.Exception.Message)"
    }
}

# Step 5: Report
if ($Failed.Count -gt 0) {
    Write-Error "Remediation failed: $($Failed -join "; ")"
    exit 1
}

Write-Output "Remediation applied: $($Done -join "; ")"
exit 0
