# 📼 RemoveWMPLegacy

Windows 11 still ships the old **Windows Media Player Legacy** (`wmplayer.exe`) next to the new Media Player app. Most companies don't need it anymore, and every component that is not there can't be attacked or cause support calls.

This remediation turns off the Windows optional feature `WindowsMediaPlayer` and keeps it off. The new **Media Player** app (`Microsoft.ZuneMusic`) is not touched.

## ✨ Features

- Disables the optional feature `WindowsMediaPlayer` with `Disable-WindowsOptionalFeature`
- **No forced restart**, the change completes with the next regular reboot
- Checks the **feature state**, not the file path, so devices don't loop as non-compliant
- Language independent, works on German, English and any other Windows language
- Devices where the feature doesn't exist count as compliant

## ⚙️ How it works

| Step | Script | What happens |
|---|---|---|
| 1 | Detect | Reads the state of `WindowsMediaPlayer`. Exit `1` if it is `Enabled` or `EnablePending`, exit `0` for every other state or if the feature doesn't exist |
| 2 | Remediate | Runs `Disable-WindowsOptionalFeature -NoRestart`. The state is `DisablePending` until the next reboot |

| Feature state | Detect result |
|---|---|
| `Enabled`, `EnablePending` | Not compliant, remediation runs |
| `DisablePending` | Compliant, waits for the next reboot |
| `Disabled`, `DisabledWithPayloadRemoved` | Compliant |
| Feature not present | Compliant |

### Why the feature state and not the path

On Windows client editions, Windows keeps the payload of a disabled optional feature on disk (for Push-button reset). The folder `C:\Program Files (x86)\Windows Media Player` with `wmplayer.exe` can stay after the feature is off. A detection that checks the path would report the device as non-compliant forever and run the remediation every day.

### Why a remediation

There is **no CSP and no Settings Catalog setting** to turn off a Windows optional feature like Windows Media Player Legacy. A remediation as SYSTEM is the simplest way to turn it off and keep it off.

## 📋 Requirements

| Requirement | Details |
|---|---|
| Windows | Windows 10 or Windows 11 with the optional feature `WindowsMediaPlayer` |
| PowerShell | Windows PowerShell 5.1, **64-bit** |
| Context | SYSTEM |

## 🔧 Configuration

| Parameter | Default | Description |
|---|---|---|
| `$FeatureName` | `WindowsMediaPlayer` | Name of the optional feature. Must be the same in both scripts |

## 🚀 Deployment

Intune admin center > **Devices** > **Scripts and remediations** > **Remediations** > **Create**

| Setting | Value |
|---|---|
| Detection script file | `RemoveWMPLegacy_Detection.ps1` |
| Remediation script file | `RemoveWMPLegacy_Remediation.ps1` |
| Run this script using the logged-on credentials | No (SYSTEM) |
| Enforce script signature check | No |
| Run script in 64-bit PowerShell | **Yes** |
| Assignment | Device groups |
| Schedule | Daily |

> **64-bit matters.** The DISM cmdlets fail in 32-bit PowerShell on 64-bit Windows, typically with `Class not registered` (German: `Klasse nicht registriert`).

## 🧪 Testing

1. Open **Windows PowerShell 5.1 as administrator** (not PowerShell 7, the DISM module often fails there with `Class not registered`).
2. Check the current state:

   ```powershell
   Get-WindowsOptionalFeature -Online -FeatureName "WindowsMediaPlayer"
   ```

   `State` shows `Enabled`.
3. Run `RemoveWMPLegacy_Detection.ps1`. It returns `Not compliant: WindowsMediaPlayer is Enabled`.
4. Run `RemoveWMPLegacy_Remediation.ps1`. It returns `Remediated: WindowsMediaPlayer disabled, restart required to complete`.
5. Run `RemoveWMPLegacy_Detection.ps1` again. It returns `Compliant: WindowsMediaPlayer is DisablePending`.
6. Restart the device. **Windows Media Player Legacy** is gone from the Start menu and the state is `Disabled`.

The same check with `dism.exe`:

```
DISM /Online /Get-FeatureInfo /FeatureName:WindowsMediaPlayer
```

## 📝 Logging

The scripts write no log file. The output is in the Intune admin center, device status of the remediation (pre-remediation detection output and remediation output).

| Exit code | Meaning |
|---|---|
| `0` | Detect: feature off, pending off or not present. Remediate: feature disabled or nothing to do |
| `1` | Detect: feature enabled, or the state could not be read. Remediate: feature could not be disabled |

## ⚠️ Good to know

- **Restart needed.** The feature stays in `DisablePending` until the next reboot. The scripts never force a restart.
- **Files can stay.** The folder under `Program Files (x86)` can still be there after the feature is off. That is expected on client editions.
- **Apps that embed the WMP control.** Old line-of-business apps that use the Windows Media Player ActiveX control for audio or video stop playing media. Check this with the business before you roll out broadly.
- **Capability variant not covered.** On some builds Windows Media Player Legacy is a Windows capability (`Media.WindowsMediaPlayer~~~~0.0.12.0`) instead of an optional feature. Check with `Get-WindowsCapability -Online -Name "*Media*"`. These scripts only handle the optional feature.
- **Turn it back on** if a user needs it: unassign the remediation, then run `DISM /Online /Enable-Feature /FeatureName:WindowsMediaPlayer` as administrator and restart.
- **No need for the WMP policies anymore.** Old GPO settings like "Do Not Show First Use Dialog Boxes" for Windows Media Player don't have to be migrated to Intune once the player is gone.

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
