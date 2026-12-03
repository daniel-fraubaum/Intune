<#
    Script:      CompanyPortalSearchShortcut_Detection.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.3
    Date:        2026-12-03
    Description: Detects whether an English-named Company Portal shortcut with the Company Portal icon
                 exists in the All Users Start Menu, so Start search finds "Intune" and "Company Portal"
                 on non-English clients.
#>

# ==== Parameters ====
$ShortcutName   = "Intune Company Portal"
$PackageName    = "Microsoft.CompanyPortal"
$AppUserModelId = "Microsoft.CompanyPortal_8wekyb3d8bbwe!App"
$StartMenuPath  = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs"
# Your company name, used for the icon folder below. Must be the same in both scripts
$CompanyName    = "CompanyName"
# Program Files, not ProgramData: standard users can create folders in ProgramData and would own them
$IconFolder     = "$env:ProgramFiles\$CompanyName\CompanyPortalSearchShortcut"

# ==== Logic ====
try {
    # Step 1: Skip devices without Company Portal
    $Package = Get-AppxPackage -AllUsers -Name $PackageName -ErrorAction SilentlyContinue
    if (-not $Package) {
        Write-Output "Compliant: $PackageName not installed, nothing to do"
        exit 0
    }

    # Step 2: Check that the shortcut exists
    $ShortcutFile = Join-Path $StartMenuPath "$ShortcutName.lnk"
    if (-not (Test-Path -Path $ShortcutFile)) {
        Write-Output "Not compliant: $ShortcutFile missing"
        exit 1
    }

    # Step 3: Check that the shortcut starts the app through Explorer
    $WshShell = New-Object -ComObject WScript.Shell
    $Shortcut = $WshShell.CreateShortcut($ShortcutFile)
    if ($Shortcut.TargetPath -ne "$env:WINDIR\explorer.exe" -or $Shortcut.Arguments -ne "shell:AppsFolder\$AppUserModelId") {
        Write-Output "Not compliant: shortcut target is incorrect"
        exit 1
    }

    # Step 4: Check that the icon exists and is used
    $IconFile = Join-Path $IconFolder "CompanyPortal.ico"
    if (-not (Test-Path -Path $IconFile) -or $Shortcut.IconLocation -notlike "$IconFile*") {
        Write-Output "Not compliant: icon missing or not set"
        exit 1
    }

    Write-Output "Compliant: $ShortcutFile present and correct"
    exit 0
}
catch {
    Write-Error "Detection failed: $($_.Exception.Message)"
    exit 1
}
