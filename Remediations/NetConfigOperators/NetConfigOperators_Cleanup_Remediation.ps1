<#
    Script:      NetConfigOperators_Cleanup_Remediation.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.1
    Date:        2026-12-03
    Description: Removes users with an outdated marker from the local group Network Configuration
                 Operators (S-1-5-32-556) and deletes their marker. Only touches users that the
                 Grant remediation added, members without a marker are left alone. Runs as SYSTEM
                 and logs every change.
#>

# ==== Parameters ====
# Must match the values in all NetConfigOperators scripts
$GroupSid         = "S-1-5-32-556"
$CompanyName      = "CompanyName"
$MarkerPath       = "HKLM:\SOFTWARE\$CompanyName\NetConfigOperators"
$MaxMarkerAgeDays = 14

# IME log folder, so the log is part of "Collect diagnostics" in the Intune admin center
$LogFile      = "$env:ProgramData\Microsoft\IntuneManagementExtension\Logs\NetConfigOperators.log"
$MaxLogSizeKB = 1024

# ==== Functions ====
function Get-GroupMemberSids {
    param([string]$GroupName)
    # ADSI reads the member SIDs, also for orphaned and Entra members
    $Group = [ADSI]"WinNT://$env:COMPUTERNAME/$GroupName,group"
    foreach ($Member in @($Group.Invoke("Members"))) {
        $SidBytes = $Member.GetType().InvokeMember("objectSid", "GetProperty", $null, $Member, $null)
        (New-Object System.Security.Principal.SecurityIdentifier($SidBytes, 0)).Value
    }
}

# ==== Logic ====
$LogFolder = Split-Path -Path $LogFile -Parent
if (-not (Test-Path -LiteralPath $LogFolder)) {
    New-Item -ItemType Directory -Path $LogFolder -Force | Out-Null
}
# Keep one old log, so the transcript does not grow forever
if ((Test-Path -LiteralPath $LogFile) -and (Get-Item -LiteralPath $LogFile).Length -gt ($MaxLogSizeKB * 1KB)) {
    Move-Item -LiteralPath $LogFile -Destination "$LogFile.old" -Force -ErrorAction SilentlyContinue
}
Start-Transcript -Path $LogFile -Append | Out-Null
$ExitCode = 0
try {
    if (-not (Test-Path -Path $MarkerPath)) {
        Write-Output "Nothing to do: no markers"
    }
    else {
        # Step 1: Resolve the localized group name from the SID
        $GroupName = ([System.Security.Principal.SecurityIdentifier]$GroupSid).Translate([System.Security.Principal.NTAccount]).Value.Split("\")[-1]
        $Group     = [ADSI]"WinNT://$env:COMPUTERNAME/$GroupName,group"
        $Key       = Get-Item -Path $MarkerPath -ErrorAction Stop
        $Cutoff    = (Get-Date).ToUniversalTime().AddDays(-$MaxMarkerAgeDays)
        $Removed   = 0

        foreach ($Sid in $Key.GetValueNames()) {
            # Step 2: Skip markers that are still fresh
            $Value = [string]$Key.GetValue($Sid)
            try {
                $LastSeen = [datetime]::Parse($Value, $null, [System.Globalization.DateTimeStyles]::RoundtripKind)
            }
            catch {
                $LastSeen = [datetime]::MinValue
            }
            if ($LastSeen -ge $Cutoff) { continue }

            # Step 3: Remove the user from the group, fall back to Remove-LocalGroupMember
            if (@(Get-GroupMemberSids -GroupName $GroupName) -contains $Sid) {
                try {
                    $Group.Remove("WinNT://$Sid")
                }
                catch {
                    Remove-LocalGroupMember -SID $GroupSid -Member $Sid -ErrorAction Stop
                }
                Write-Output "Removed: $Sid from $GroupName (last seen $Value), effective at the next sign-in"
                $Removed++
            }
            else {
                Write-Output "Not a member anymore: $Sid (last seen $Value)"
            }

            # Step 4: Delete the marker
            Remove-ItemProperty -Path $MarkerPath -Name $Sid -Force -ErrorAction Stop
            Write-Output "Marker deleted: $Sid"
        }

        Write-Output "Remediated: $Removed user(s) removed from $GroupName"
    }
}
catch {
    Write-Error "Remediation failed: $($_.Exception.Message)"
    $ExitCode = 1
}

Stop-Transcript | Out-Null
exit $ExitCode
