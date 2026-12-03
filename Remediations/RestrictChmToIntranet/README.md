# 📘 RestrictChmToIntranet

Compiled HTML Help files (`.chm`) are still a popular way to deliver malware. A `.chm` file can run script and launch programs, and it looks like harmless documentation. Windows decides from which security zones `.chm` content may be shown with the value `MaxAllowedZone` under `HTMLHelp\1.x\ItssRestrictions`.

This remediation sets `MaxAllowedZone` to `1`: `.chm` files open from the local computer and from the Local intranet zone (for example a help file on an internal file share), but **never from Trusted sites, the Internet zone or Restricted sites**. It writes the value for 64-bit and 32-bit apps and keeps it there.

## ✨ Features

- Sets `MaxAllowedZone` to `1`, `.chm` content only from Local Machine and Local intranet
- Covers both registry views, so 64-bit and 32-bit apps that call HTML Help get the same rule
- Runs as **SYSTEM**, no user interaction
- Re-enforces the value on every run if someone changes it

## ⚙️ How it works

| Step | Script | What happens |
|---|---|---|
| 1 | Detect | Reads `MaxAllowedZone` in both registry views |
| 2 | Detect | Exit `0` if both are `1`, exit `1` if one is missing or has another value. The output names the view that doesn't match |
| 3 | Remediate | Creates the keys if needed and sets `MaxAllowedZone` to `1` as `REG_DWORD` in both views |

| Registry key | Value | Type | Data |
|---|---|---|---|
| `HKLM\SOFTWARE\Microsoft\HTMLHelp\1.x\ItssRestrictions` | `MaxAllowedZone` | `REG_DWORD` | `1` |
| `HKLM\SOFTWARE\WOW6432Node\Microsoft\HTMLHelp\1.x\ItssRestrictions` | `MaxAllowedZone` | `REG_DWORD` | `1` |

What the values mean:

| MaxAllowedZone | Local Machine | Local intranet | Trusted sites | Internet | Restricted sites |
|---|---|---|---|---|---|
| `0` | ✅ | ❌ | ❌ | ❌ | ❌ |
| `1` | ✅ | ✅ | ❌ | ❌ | ❌ |
| `2` | ✅ | ✅ | ✅ | ❌ | ❌ |
| `3` | ✅ | ✅ | ✅ | ✅ | ❌ |
| `4` | ✅ | ✅ | ✅ | ✅ | ✅ |

### Why a remediation

There is **no CSP and no Settings Catalog setting** for `ItssRestrictions`. The only HTML Help policies in Intune (`ADMX_Help`) restrict which folders may use the `Shortcut` and `WinHelp` commands, not from which zones `.chm` files open. The value lives outside the `Policies` key, so a remediation as SYSTEM is the simplest way to set it and keep it.

## 📋 Requirements

| Requirement | Details |
|---|---|
| Windows | Windows 10 or Windows 11 |
| PowerShell | Windows PowerShell 5.1, 64-bit |
| Context | SYSTEM |

## 🔧 Configuration

| Parameter | Script | Default | Description |
|---|---|---|---|
| `$RegPaths` | Both | `ItssRestrictions` in the 64-bit and the `WOW6432Node` view | Keys that get the value. Must be the same in both scripts |
| `$ValueName` | Both | `MaxAllowedZone` | Registry value. Must be the same in both scripts |
| `$Expected` / `$Value` | Detect / Remediate | `1` | Highest zone that may show `.chm` content. Use `0` if nobody needs help files from file shares |

## 🚀 Deployment

Intune admin center > **Devices** > **Scripts and remediations** > **Remediations** > **Create**

| Setting | Value |
|---|---|
| Detection script file | `RestrictChmToIntranet_Detection.ps1` |
| Remediation script file | `RestrictChmToIntranet_Remediation.ps1` |
| Run this script using the logged-on credentials | No (SYSTEM) |
| Enforce script signature check | No |
| Run script in 64-bit PowerShell | Yes |
| Assignment | Device groups |
| Schedule | Daily |

## 🧪 Testing

1. Run `RestrictChmToIntranet_Remediation.ps1` in an elevated PowerShell.
2. Check the values:

   ```
   reg query "HKLM\SOFTWARE\Microsoft\HTMLHelp\1.x\ItssRestrictions" /v MaxAllowedZone
   reg query "HKLM\SOFTWARE\WOW6432Node\Microsoft\HTMLHelp\1.x\ItssRestrictions" /v MaxAllowedZone
   ```

   Both show `0x1`.
3. Run `RestrictChmToIntranet_Detection.ps1`. It returns `Compliant: MaxAllowedZone is 1 in all registry views`.
4. Open a `.chm` file from a local folder. The content shows.
5. Open a `.chm` file from a path in the Internet zone. The window opens, but the content shows **Navigation to the webpage was canceled**.

## 📝 Logging

The scripts write no log file. The output is in the Intune admin center, device status of the remediation (pre-remediation detection output and remediation output).

| Exit code | Meaning |
|---|---|
| `0` | Detect: `MaxAllowedZone` is `1` in both views. Remediate: values set |
| `1` | Detect: value missing or different in at least one view. Remediate: values could not be set |

## ⚠️ Good to know

- **Intranet zone on cloud-only devices.** Which zone a file share is in depends on the Internet Explorer zone settings, which Windows still uses. A path like `\\server\share` usually counts as Local intranet. A path with dots, like `\\fs01.contoso.com\share`, counts as Internet unless it is mapped to the Local intranet zone (Settings Catalog: **Site to Zone Assignment List**). If help files on a share stop working, check the zone first.
- **Downloaded files.** A `.chm` file with a Mark of the Web (downloaded from the Internet or saved from an email) is treated as Internet zone, even if it is stored locally. The user can still remove the mark with **Unblock** in the file properties.
- **`0` is stricter.** If nobody opens help files from file shares, set `0`. Then only local `.chm` files work.
- **Only `.chm` content.** The value doesn't affect the old WinHelp (`.hlp`) format or the HTML Help ActiveX control in web pages (`HHRestrictions`).
- **No restart needed.** HTML Help reads the value the next time a `.chm` file opens.

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
