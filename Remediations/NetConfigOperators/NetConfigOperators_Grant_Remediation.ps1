<#
    Script:      NetConfigOperators_Grant_Remediation.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.2
    Date:        2026-12-03
    Description: Adds the signed-in Entra user by SID to the local group Network Configuration
                 Operators (S-1-5-32-556) and writes a marker with a UTC timestamp. Only users with
                 a marker are removed later by the Cleanup remediation. Members without a marker
                 are left alone. Runs as SYSTEM and logs every change.
#>

# ==== Parameters ====
# Must match the values in all NetConfigOperators scripts
$GroupSid       = "S-1-5-32-556"
$CompanyName    = "CompanyName"
$MarkerPath     = "HKLM:\SOFTWARE\$CompanyName\NetConfigOperators"
$OnlyEntraUsers = $true

# IME log folder, so the log is part of "Collect diagnostics" in the Intune admin center
$LogFile      = "$env:ProgramData\Microsoft\IntuneManagementExtension\Logs\NetConfigOperators.log"
$MaxLogSizeKB = 1024

# ==== Functions ====
function Get-InteractiveUserSids {
    # Owners of explorer.exe are the users with an interactive session
    $Sids = Get-CimInstance -ClassName Win32_Process -Filter "Name = 'explorer.exe'" -ErrorAction Stop |
        ForEach-Object { (Invoke-CimMethod -InputObject $_ -MethodName GetOwnerSid).Sid } |
        Where-Object { $_ } |
        Sort-Object -Unique
    if ($OnlyEntraUsers) {
        $Sids = $Sids | Where-Object { $_ -like "S-1-12-1-*" }
    }
    return @($Sids)
}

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
    # Step 1: Resolve the localized group name from the SID
    $GroupName = ([System.Security.Principal.SecurityIdentifier]$GroupSid).Translate([System.Security.Principal.NTAccount]).Value.Split("\")[-1]

    # Step 2: Find the signed-in user, only grant if exactly one user is signed in
    # @() keeps a single SID as array, otherwise [0] returns the first character
    $UserSids = @(Get-InteractiveUserSids)
    if ($UserSids.Count -ne 1) {
        Write-Output "Skipped: $($UserSids.Count) signed-in Entra users, need exactly one"
    }
    else {
        $UserSid  = $UserSids[0]
        $Now      = (Get-Date).ToUniversalTime().ToString("o")
        $IsMember = @(Get-GroupMemberSids -GroupName $GroupName) -contains $UserSid
        $Marker   = (Get-ItemProperty -Path $MarkerPath -Name $UserSid -ErrorAction SilentlyContinue).$UserSid

        if ($IsMember -and -not $Marker) {
            # Step 3a: Member without marker, added by someone else, leave it alone
            Write-Output "Unchanged: $UserSid is a member of $GroupName without marker, managed outside this remediation"
        }
        else {
            if (-not $IsMember) {
                # Step 3b: Add the user by SID, fall back to Add-LocalGroupMember
                try {
                    ([ADSI]"WinNT://$env:COMPUTERNAME/$GroupName,group").Add("WinNT://$UserSid")
                }
                catch {
                    Add-LocalGroupMember -SID $GroupSid -Member $UserSid -ErrorAction Stop
                }
                if (-not (@(Get-GroupMemberSids -GroupName $GroupName) -contains $UserSid)) {
                    throw "$UserSid is still not a member of $GroupName after adding"
                }
                Write-Output "Added: $UserSid to $GroupName, effective at the next sign-in"
            }

            # Step 4: Create or refresh the marker
            if (-not (Test-Path -Path $MarkerPath)) {
                New-Item -Path $MarkerPath -Force -ErrorAction Stop | Out-Null
            }
            New-ItemProperty -Path $MarkerPath -Name $UserSid -Value $Now -PropertyType String -Force -ErrorAction Stop | Out-Null
            Write-Output "Marker: $UserSid = $Now"
        }
    }
}
catch {
    Write-Error "Remediation failed: $($_.Exception.Message)"
    $ExitCode = 1
}

Stop-Transcript | Out-Null
exit $ExitCode
