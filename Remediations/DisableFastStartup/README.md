# ⚡ DisableFastStartup

Windows Fast Startup (hybrid shutdown) doesn't really shut down. On **Shut down**, Windows logs off the user and hibernates the kernel session to `hiberfil.sys`. On the next start, it resumes that session instead of doing a full boot. The result: the uptime keeps counting across shutdowns, and devices that users "shut down every evening" can run for weeks without a real restart.

This remediation turns Fast Startup off, so **Shut down** is a full shutdown again, and keeps it off.

## ✨ Features

- Sets `HiberbootEnabled` to `0`, Fast Startup is off
- Runs as **SYSTEM**, no user interaction
- Re-enforces the setting on every run if someone turns it back on
- Detects the policy **Require use of fast startup** and reports it, because that policy overrides the local setting

## ⚙️ How it works

| Step | Script | What happens |
|---|---|---|
| 1 | Detect | Checks if the policy **Require use of fast startup** forces Fast Startup on. Exit `1` if yes |
| 2 | Detect | Reads `HiberbootEnabled`. Exit `0` if it is `0`, exit `1` if it has another value or is missing |
| 3 | Remediate | Creates the key if needed and sets `HiberbootEnabled` to `0` as `REG_DWORD` |

| Registry key | Value | Type | Data |
|---|---|---|---|
| `HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power` | `HiberbootEnabled` | `REG_DWORD` | `0` = Fast Startup off, `1` = Fast Startup on (Windows default) |
| `HKLM\SOFTWARE\Policies\Microsoft\Windows\System` | `HiberbootEnabled` | `REG_DWORD` | Only read. `1` = policy **Require use of fast startup** is enabled |

### Why turn it off

- **Uptime and restarts.** With Fast Startup, a shutdown doesn't reset the kernel session. Pending restarts after updates, driver installs or policy changes only happen on a real **Restart**. Uptime-based tools like [RebootReminder](../RebootReminder) see weeks of uptime on devices that users shut down every day.
- **Predictable state.** Every start after a shutdown is a full boot, which avoids "it works after a restart, but not after shutdown" support calls.

The cost is a slightly slower start after a shutdown. **Restart** was always a full boot and doesn't change.

### Why a remediation

There is **no CSP and no Settings Catalog setting** that turns Fast Startup off. The policy **Require use of fast startup** (`ADMX_WinInit/Hiberboot`) can only force it **on**. Disabled or not configured, it falls back to the local setting. The local setting is the registry value above, so a remediation as SYSTEM is the simplest way to set it and keep it.

## 📋 Requirements

| Requirement | Details |
|---|---|
| Windows | Windows 10 or Windows 11 |
| PowerShell | Windows PowerShell 5.1, 64-bit |
| Context | SYSTEM |

## 🔧 Configuration

| Parameter | Script | Default | Description |
|---|---|---|---|
| `$RegPath` | Both | `HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power` | Location of `HiberbootEnabled`. Must be the same in both scripts |
| `$ValueName` | Both | `HiberbootEnabled` | Registry value. Must be the same in both scripts |
| `$Expected` / `$Value` | Detect / Remediate | `0` | `0` turns Fast Startup off |
| `$PolicyRegPath` | Detect | `HKLM:\SOFTWARE\Policies\Microsoft\Windows\System` | Location of the **Require use of fast startup** policy |

## 🚀 Deployment

Intune admin center > **Devices** > **Scripts and remediations** > **Remediations** > **Create**

| Setting | Value |
|---|---|
| Detection script file | `DisableFastStartup_Detection.ps1` |
| Remediation script file | `DisableFastStartup_Remediation.ps1` |
| Run this script using the logged-on credentials | No (SYSTEM) |
| Enforce script signature check | No |
| Run script in 64-bit PowerShell | Yes |
| Assignment | Device groups |
| Schedule | Daily |

## 🧪 Testing

1. Run `DisableFastStartup_Remediation.ps1` in an elevated PowerShell.
2. Check the value:

   ```
   reg query "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power" /v HiberbootEnabled
   ```

   It shows `0x0`.
3. Run `DisableFastStartup_Detection.ps1`. It returns `Compliant: HiberbootEnabled is 0`.
4. Open **Control Panel** > **Power Options** > **Choose what the power buttons do**. **Turn on fast startup** is not selected.
5. Shut down the device, start it again and check **Task Manager** > **Performance** > **CPU** > **Up time**. It starts near zero.

## 📝 Logging

The scripts write no log file. The output is in the Intune admin center, device status of the remediation (pre-remediation detection output and remediation output).

| Exit code | Meaning |
|---|---|
| `0` | Detect: `HiberbootEnabled` is `0`. Remediate: value set |
| `1` | Detect: `HiberbootEnabled` has another value or is missing, or the policy **Require use of fast startup** forces Fast Startup on. Remediate: value could not be set |

## ⚠️ Good to know

- **Policy wins.** If **Require use of fast startup** is enabled by GPO or Intune, Fast Startup stays on and the device stays non-compliant. Remove that policy first. Detect says so in its output.
- **No restart needed.** The change applies to the next shutdown.
- **Hibernation stays as it is.** The remediation only turns off Fast Startup. Hibernate in the power menu is not touched.
- **Users can't turn it back on for long.** If a user or a vendor tool turns Fast Startup on again, the next remediation run turns it off.
- **Microsoft's view.** Microsoft generally doesn't recommend turning Fast Startup off on consumer PCs, because it makes cold starts slower. On managed business devices, predictable restarts are usually worth more than a few seconds of boot time.

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
