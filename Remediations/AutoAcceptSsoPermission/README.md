# 🔐 AutoAcceptSsoPermission

In the European Economic Area, Windows no longer signs users in to other Microsoft apps and services automatically after the Windows sign-in. The first time an app wants to use the Windows account, users get a **"Continue to sign in?"** prompt. On managed company devices that is mostly noise, and users who click **Don't sign in** end up with broken SSO in Office, Edge or the Company Portal.

Since the **July 2026 security update** (KB5101650) for Windows 11 24H2 and 25H2, admins can accept that prompt automatically with the registry policy `AutoAcceptSsoPermission`. There is no Settings Catalog entry and no ADMX for it yet, so this remediation sets the value and keeps it.

## ✨ Features

- Sets `AutoAcceptSsoPermission` to `1` under the Windows AAD policy key
- Runs as **SYSTEM**, no user interaction
- Detection reports when the device is still on a build that ignores the value, so you see which devices are missing the July 2026 update
- Re-enforces the value on every run if someone removes it

## ⚙️ How it works

| Step | Script | What happens |
|---|---|---|
| 1 | Detect | Reads the build number and update revision and notes in the output if the build is too old |
| 2 | Detect | Reads `AutoAcceptSsoPermission`. Exit `0` if it is `1`, exit `1` if it is missing or has another value |
| 3 | Remediate | Creates the policy key if needed, sets the value to `1` as `REG_DWORD` and verifies it |

| Registry key | Value | Type | Data |
|---|---|---|---|
| `HKLM\SOFTWARE\Policies\Microsoft\Windows\AAD` | `AutoAcceptSsoPermission` | `REG_DWORD` | `1` = accept the SSO prompt automatically |

### Why a remediation

Microsoft documents the setting only as a registry policy. There is **no CSP and no Settings Catalog setting** yet. A remediation as SYSTEM is the simplest way to set it, see the status per device and keep it.

## 📋 Requirements

| Requirement | Details |
|---|---|
| Windows | Windows 11 24H2 (build 26100.8875 or later) or 25H2 (build 26200.8875 or later), July 2026 update KB5101650 or newer |
| Accounts | Microsoft Entra ID accounts on managed devices. Personal Microsoft accounts still get the prompt |
| PowerShell | Windows PowerShell 5.1, 64-bit |
| Context | SYSTEM |

## 🔧 Configuration

| Parameter | Script | Default | Description |
|---|---|---|---|
| `$RegPath` | Both | `HKLM:\SOFTWARE\Policies\Microsoft\Windows\AAD` | Policy key. Must be the same in both scripts |
| `$ValueName` | Both | `AutoAcceptSsoPermission` | Registry value. Must be the same in both scripts |
| `$Expected` / `$Value` | Detect / Remediate | `1` | Value to set |
| `$MinUbr` | Detect | `26100 = 8875`, `26200 = 8875` | Minimum update revision per build that honors the value. Only used for the note in the output |

## 🚀 Deployment

Intune admin center > **Devices** > **Scripts and remediations** > **Remediations** > **Create**

| Setting | Value |
|---|---|
| Detection script file | `AutoAcceptSsoPermission_Detection.ps1` |
| Remediation script file | `AutoAcceptSsoPermission_Remediation.ps1` |
| Run this script using the logged-on credentials | No (SYSTEM) |
| Enforce script signature check | No |
| Run script in 64-bit PowerShell | Yes |
| Assignment | Device groups |
| Schedule | Daily |

## 🧪 Testing

1. Run `AutoAcceptSsoPermission_Remediation.ps1` in an elevated PowerShell.
2. Check the value:

   ```
   reg query "HKLM\SOFTWARE\Policies\Microsoft\Windows\AAD" /v AutoAcceptSsoPermission
   ```

   It shows `0x1`.
3. Run `AutoAcceptSsoPermission_Detection.ps1`. It returns `Compliant: AutoAcceptSsoPermission is 1`. On an older build the output adds a note that Windows ignores the value.
4. Sign in with an Entra ID user who never accepted the prompt and open Outlook, Teams, Edge or the Company Portal. No **Continue to sign in?** prompt appears, the apps sign in silently.

## 📝 Logging

The scripts write no log file. The output is in the Intune admin center, device status of the remediation (pre-remediation detection output and remediation output).

| Exit code | Meaning |
|---|---|
| `0` | Detect: value is `1`. Remediate: value set |
| `1` | Detect: value missing or different. Remediate: value could not be set |

## ⚠️ Good to know

- **Build first.** Without the July 2026 update, Windows ignores the value and the prompt still shows. The detection output tells you which devices are affected. Check the update status before you roll out.
- **Only the prompt.** The policy only removes the consent prompt. Conditional Access, MFA, device compliance and app consent in Entra ID still apply.
- **Users lose a visual cue.** Without the prompt users no longer see that their work account is passed to an app. Check whether your acceptable use policy or privacy notice should mention it.
- **Test users who declined before.** Users who accepted the prompt don't see it again anyway. Include a user who clicked **Don't sign in** in your pilot and check that SSO works for them after the policy is set.
- **Settings Catalog may follow.** Microsoft is looking at more admin controls for the sign-in experience. Once there is a Settings Catalog entry, switch to it and retire this remediation.

## 📚 References

- [Admin control for SSO prompts in Windows](https://learn.microsoft.com/entra/identity/devices/sso-admin-control)
- [Blog: Finally, admin control for the Windows SSO prompt](https://headsinthecloud.blog/2026/07/16/finally-admin-control-for-the-windows-sso-prompt/)

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
