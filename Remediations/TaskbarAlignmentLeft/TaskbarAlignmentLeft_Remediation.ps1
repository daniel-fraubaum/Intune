<#
    Script:      TaskbarAlignmentLeft_Remediation.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-03
    Description: Aligns the Windows 11 taskbar of the signed-in user to the left (TaskbarAl = 0).
                 Creates the key if needed and notifies Explorer, so the taskbar usually moves
                 without sign-out.
#>

# ==============================
# Parameters
# ==============================

$RegPath   = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
$ValueName = "TaskbarAl"
$Value     = 0          # 0 = left, 1 = center (Windows default)

# ==============================
# Remediation Logic
# ==============================

try {
    # Step 1: Create the key if needed
    if (-not (Test-Path -Path $RegPath)) {
        New-Item -Path $RegPath -Force -ErrorAction Stop | Out-Null
    }

    # Step 2: Set the value
    New-ItemProperty -Path $RegPath -Name $ValueName -Value $Value -PropertyType DWord -Force -ErrorAction Stop | Out-Null

    # Step 3: Verify
    $Current = (Get-ItemProperty -Path $RegPath -Name $ValueName -ErrorAction Stop).$ValueName
    if ($Current -ne $Value) {
        Write-Error "Remediation failed: $ValueName is $Current after the update"
        exit 1
    }
}
catch {
    Write-Error "Remediation failed: $($_.Exception.Message)"
    exit 1
}

# Step 4: Tell Explorer that taskbar settings changed (WM_SETTINGCHANGE "TraySettings")
try {
    if (-not ("TaskbarNotify" -as [type])) {
        Add-Type -ErrorAction Stop -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class TaskbarNotify {
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
}
"@
    }
    $Result = [UIntPtr]::Zero
    [TaskbarNotify]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, "TraySettings", 0x0002, 5000, [ref]$Result) | Out-Null
    Write-Output "Remediation applied: $ValueName set to $Value, Explorer notified"
}
catch {
    Write-Output "Remediation applied: $ValueName set to $Value, Explorer not notified ($($_.Exception.Message)), the taskbar moves after the next sign-in"
}
exit 0
