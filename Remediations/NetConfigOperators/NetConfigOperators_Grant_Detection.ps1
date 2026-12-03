<#
    Script:      NetConfigOperators_Grant_Detection.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.3
    Date:        2026-12-03
    Description: Detects whether the signed-in Entra user is a member of the local group
                 Network Configuration Operators (S-1-5-32-556) and whether the marker of this
                 remediation is fresh. Assign to an Entra device group (every user on these devices)
                 or to an Entra user group with an assignment filter for the allowed devices.
                 Runs as SYSTEM.
#>

# ==== Parameters ====
# Must match the values in all NetConfigOperators scripts
$GroupSid           = "S-1-5-32-556"
$CompanyName        = "CompanyName"
$MarkerPath         = "HKLM:\SOFTWARE\$CompanyName\NetConfigOperators"
$OnlyEntraUsers     = $true
$MarkerRefreshHours = 20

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
try {
    # Step 1: Resolve the localized group name from the SID
    $GroupName = ([System.Security.Principal.SecurityIdentifier]$GroupSid).Translate([System.Security.Principal.NTAccount]).Value.Split("\")[-1]

    # Step 2: Find the signed-in user
    # @() keeps a single SID as array, otherwise [0] returns the first character
    $UserSids = @(Get-InteractiveUserSids)
    if ($UserSids.Count -eq 0) {
        Write-Output "Compliant: no signed-in Entra user"
        exit 0
    }
    if ($UserSids.Count -gt 1) {
        Write-Output "Compliant: $($UserSids.Count) signed-in users, skipped to avoid granting the wrong user"
        exit 0
    }
    $UserSid = $UserSids[0]

    # Step 3: Check membership and marker
    $IsMember = @(Get-GroupMemberSids -GroupName $GroupName) -contains $UserSid
    $Marker   = (Get-ItemProperty -Path $MarkerPath -Name $UserSid -ErrorAction SilentlyContinue).$UserSid

    if (-not $IsMember) {
        Write-Output "Not compliant: $UserSid is not a member of $GroupName"
        exit 1
    }
    if (-not $Marker) {
        Write-Output "Compliant: $UserSid is a member of $GroupName without marker, managed outside this remediation"
        exit 0
    }

    $LastSeen = [datetime]::Parse($Marker, $null, [System.Globalization.DateTimeStyles]::RoundtripKind)
    if ($LastSeen -lt (Get-Date).ToUniversalTime().AddHours(-$MarkerRefreshHours)) {
        Write-Output "Not compliant: marker for $UserSid is older than $MarkerRefreshHours hours ($Marker)"
        exit 1
    }

    Write-Output "Compliant: $UserSid is a member of $GroupName, marker $Marker"
    exit 0
}
catch {
    Write-Output "Not compliant: detection failed: $($_.Exception.Message)"
    exit 1
}
