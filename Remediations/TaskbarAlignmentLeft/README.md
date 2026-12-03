# ⬅️ TaskbarAlignmentLeft

Windows 11 centers the taskbar icons and the Start button. Many users, especially after years of Windows 10, want them on the left. There is no policy for the alignment, it is a per-user setting in the registry.

This remediation aligns the taskbar of the signed-in user to the left and sets it back on every run if the user changes it.

## ✨ Features

- Sets `TaskbarAl` to `0` for the signed-in user, taskbar icons and Start button on the left
- Runs in the **user context**, because the setting lives in `HKCU`
- Creates the registry key if it is missing
- Notifies Explorer after the change, so the taskbar usually moves right away without sign-out
- Windows 10 devices are reported as compliant and left alone

## ⚙️ How it works

| Step | Script | What happens |
|---|---|---|
| 1 | Detect | Checks the build. Below 22000 (Windows 10) exit `0` |
| 2 | Detect | Reads `TaskbarAl`. Exit `0` if it is `0`, exit `1` if it is `1` or missing (missing = Windows default, centered) |
| 3 | Remediate | Creates the key if needed, sets `TaskbarAl` to `0` as `REG_DWORD` and verifies it |
| 4 | Remediate | Sends `WM_SETTINGCHANGE` with `TraySettings` to all windows, so Explorer reloads the taskbar settings |

| Registry key | Value | Type | Data |
|---|---|---|---|
| `HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced` | `TaskbarAl` | `REG_DWORD` | `0` = left, `1` = center (Windows default) |

### Why a remediation

There is **no CSP and no Settings Catalog setting** for the taskbar alignment. The only way to set it is the per-user registry value, so a remediation that runs as the signed-in user is the simplest way to deploy and keep it.

## 📋 Requirements

| Requirement | Details |
|---|---|
| Windows | Windows 11 (Windows 10 is skipped) |
| PowerShell | Windows PowerShell 5.1, 64-bit |
| Context | Signed-in user (`HKCU`) |

## 🔧 Configuration

| Parameter | Script | Default | Description |
|---|---|---|---|
| `$Expected` / `$Value` | Detect / Remediate | `0` | `0` = left, `1` = center. Must be the same in both scripts |
| `$MinBuild` | Detect | `22000` | Lowest build that is treated as Windows 11 |

## 🚀 Deployment

Intune admin center > **Devices** > **Scripts and remediations** > **Remediations** > **Create**

| Setting | Value |
|---|---|
| Detection script file | `TaskbarAlignmentLeft_Detection.ps1` |
| Remediation script file | `TaskbarAlignmentLeft_Remediation.ps1` |
| Run this script using the logged-on credentials | Yes (signed-in user) |
| Enforce script signature check | No |
| Run script in 64-bit PowerShell | Yes |
| Assignment | User groups or device groups in scope |
| Schedule | Daily, or **Once** if left should only be the starting point |

## 🧪 Testing

1. Sign in as a standard user and run `TaskbarAlignmentLeft_Remediation.ps1` in a normal (not elevated) PowerShell.
2. Check the value:

   ```
   reg query "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v TaskbarAl
   ```

   It shows `0x0`.
3. The taskbar icons and the Start button move to the left. If they don't, sign out and in again.
4. Run `TaskbarAlignmentLeft_Detection.ps1`. It returns `Compliant: TaskbarAl is 0`.

## 📝 Logging

The scripts write no log file. The output is in the Intune admin center, device status of the remediation (pre-remediation detection output and remediation output).

| Exit code | Meaning |
|---|---|
| `0` | Detect: `TaskbarAl` is `0` or the device runs Windows 10. Remediate: value set |
| `1` | Detect: `TaskbarAl` is `1` or missing. Remediate: value could not be set |

## ⚠️ Good to know

- **Users can change it back** in **Settings** > **Personalization** > **Taskbar** > **Taskbar behaviors**. With a daily schedule the next run sets it back to left. If left should only be the default and users may choose, use the schedule **Once**.
- **Explorer notification.** If the notification fails (for example in Constrained Language Mode, where `Add-Type` is blocked), the value is still set and the taskbar moves after the next sign-in. The output says so.
- **No user, no run.** The scripts change the profile of the signed-in user. Users who never sign in while the remediation runs don't get the setting.
- **New devices.** On a fresh device the value doesn't exist yet. Detection reports it as not compliant and the remediation creates it, which is expected.

## 📚 References

- [Reference for Windows 11 settings (Taskbar alignment)](https://learn.microsoft.com/windows/apps/develop/settings/settings-windows-11)
- [Blog: Intune Remediation, Windows 11 taskbar alignment left](https://headsinthecloud.blog/2025/03/03/intune-remediation-windows-11-taskbar-alignment-left/)

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
