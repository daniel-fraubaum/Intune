<#
    Script:      EnsureServicesRunning_Remediation.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-03
    Description: Sets every service in $Services to the expected startup type
                 (Automatic or AutomaticDelayedStart) and starts it if it isn't running.
                 Exits 1 if one of the services could not be configured or started.
#>

# ==============================
# Parameters
# ==============================

# Services to fix. StartupType: "Automatic" or "AutomaticDelayedStart". Must be the same in both scripts.
$Services = @(
    @{ Name = "wuauserv"; StartupType = "Automatic" }
)

# $true = services that don't exist on the device are skipped, $false = reported as error
$IgnoreMissing = $true

# ==============================
# Remediation Logic
# ==============================

$Failed = @()
$Fixed  = @()

foreach ($Entry in $Services) {
    $Name = $Entry.Name

    try {
        # Step 1: Check whether the service exists
        $Service = Get-Service -Name $Name -ErrorAction SilentlyContinue
        if ($null -eq $Service) {
            if (-not $IgnoreMissing) {
                $Failed += "$Name not found"
            }
            continue
        }

        # Step 2: Set the startup type with sc.exe, so the Service Control Manager applies it right away
        $ScStart = if ($Entry.StartupType -eq "AutomaticDelayedStart") { "delayed-auto" } else { "auto" }
        $ScOutput = & sc.exe config $Name start= $ScStart 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "sc.exe config failed with exit code $LASTEXITCODE ($(($ScOutput | Out-String).Trim()))"
        }

        # Step 3: Start the service if it isn't running
        $Service = Get-Service -Name $Name
        if ($Service.Status -ne "Running") {
            Start-Service -Name $Name -ErrorAction Stop
            $Service = Get-Service -Name $Name
            $Service.WaitForStatus("Running", [TimeSpan]::FromSeconds(30))
        }

        $Fixed += "$Name ($($Entry.StartupType), Running)"
    }
    catch {
        $Failed += "${Name}: $($_.Exception.Message)"
    }
}

# Step 4: Report
if ($Failed.Count -gt 0) {
    Write-Error "Remediation failed: $($Failed -join "; ")"
    exit 1
}

Write-Output "Remediation applied: $($Fixed -join "; ")"
exit 0
