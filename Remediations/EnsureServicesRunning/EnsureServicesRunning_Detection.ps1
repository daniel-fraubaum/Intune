<#
    Script:      EnsureServicesRunning_Detection.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-03
    Description: Detects whether every service in $Services has the expected startup type
                 (Automatic or AutomaticDelayedStart) and is running.
                 Lists every service that doesn't match in the output.
                 Exit 0 = compliant, exit 1 = remediation required.
#>

# ==============================
# Parameters
# ==============================

# Services to check. StartupType: "Automatic" or "AutomaticDelayedStart". Must be the same in both scripts.
$Services = @(
    @{ Name = "wuauserv"; StartupType = "Automatic" }
)

# $true = services that don't exist on the device are skipped, $false = reported as not compliant
$IgnoreMissing = $true

# ==============================
# Detection Logic
# ==============================

$Issues = @()

foreach ($Entry in $Services) {
    $Name = $Entry.Name

    # Step 1: Check whether the service exists
    $Service = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if ($null -eq $Service) {
        if (-not $IgnoreMissing) {
            $Issues += "$Name not found"
        }
        continue
    }

    # Step 2: Read the startup type from the service configuration (Start 2 = Automatic, DelayedAutostart 1 = delayed)
    $Config  = Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$Name" -ErrorAction SilentlyContinue
    $Start   = [int]$Config.Start
    $Delayed = [int]$Config.DelayedAutostart -eq 1

    if ($Start -ne 2) {
        $Issues += "$Name startup type is $($Service.StartType)"
    }
    elseif ($Entry.StartupType -eq "AutomaticDelayedStart" -and -not $Delayed) {
        $Issues += "$Name is Automatic, expected Automatic (Delayed Start)"
    }
    elseif ($Entry.StartupType -eq "Automatic" -and $Delayed) {
        $Issues += "$Name is Automatic (Delayed Start), expected Automatic"
    }

    # Step 3: Check the status
    if ($Service.Status -ne "Running") {
        $Issues += "$Name is $($Service.Status)"
    }
}

# Step 4: Report
if ($Issues.Count -eq 0) {
    Write-Output "Compliant: all services have the expected startup type and are running"
    exit 0
}

Write-Output "Not compliant: $($Issues -join "; ")"
exit 1
