<#
    Script:      DesktopShortcuts_Detection.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-03
    Description: Detects whether the shortcuts in $Shortcuts exist on the Public Desktop with the
                 configured target, arguments and icon (Ensure = "Present"), or are gone (Ensure = "Absent").
                 Shortcuts whose target is not installed are skipped, so devices without the app stay compliant.
                 Exit 0 = compliant, exit 1 = remediation required.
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
# Functions
# ==============================

function Get-NormalizedIcon {
    param([string]$Icon)
    if ([string]::IsNullOrWhiteSpace($Icon) -or $Icon -eq ",0") { return "" }
    $Icon = [Environment]::ExpandEnvironmentVariables($Icon)
    if ($Icon -notmatch ",-?\d+$") { $Icon = "$Icon,0" }
    return $Icon
}

# ==============================
# Detection Logic
# ==============================

$PublicDesktop = [Environment]::GetFolderPath("CommonDesktopDirectory")
$Shell         = New-Object -ComObject WScript.Shell
$Issues        = @()

foreach ($Entry in $Shortcuts) {
    $LnkPath = Join-Path -Path $PublicDesktop -ChildPath "$($Entry.Name).lnk"

    # Step 1: Absent shortcuts must not exist
    if ($Entry.Ensure -eq "Absent") {
        if (Test-Path -LiteralPath $LnkPath) {
            $Issues += "$($Entry.Name) exists, should be removed"
        }
        continue
    }

    # Step 2: Skip shortcuts whose target is not installed
    $Target = [Environment]::ExpandEnvironmentVariables($Entry.TargetPath)
    if ($SkipIfTargetMissing -and -not (Test-Path -LiteralPath $Target)) {
        continue
    }

    # Step 3: Check that the shortcut exists
    if (-not (Test-Path -LiteralPath $LnkPath)) {
        $Issues += "$($Entry.Name) missing"
        continue
    }

    # Step 4: Compare target, arguments and icon
    $Lnk = $Shell.CreateShortcut($LnkPath)
    if ($Lnk.TargetPath -ne $Target) {
        $Issues += "$($Entry.Name) target is '$($Lnk.TargetPath)'"
    }
    if ("$($Lnk.Arguments)" -ne "$($Entry.Arguments)") {
        $Issues += "$($Entry.Name) arguments are '$($Lnk.Arguments)'"
    }
    $ExpectedIcon = Get-NormalizedIcon -Icon $Entry.IconLocation
    if ($ExpectedIcon -and (Get-NormalizedIcon -Icon $Lnk.IconLocation) -ne $ExpectedIcon) {
        $Issues += "$($Entry.Name) icon is '$($Lnk.IconLocation)'"
    }
}

# Step 5: Report
if ($Issues.Count -eq 0) {
    Write-Output "Compliant: all desktop shortcuts match"
    exit 0
}

Write-Output "Not compliant: $($Issues -join "; ")"
exit 1
