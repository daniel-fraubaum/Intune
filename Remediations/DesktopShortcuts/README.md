# 🖥️ DesktopShortcuts

Win32 apps often don't create a desktop shortcut, and Store apps never do. Users still ask for "the icon on the desktop". This remediation puts shortcuts on the **Public Desktop**, so every user of the device sees them, and keeps them there.

One package handles a list of shortcuts: classic programs (`.exe`), Store apps (via their AppUserModelID) and websites (via Edge). Shortcuts can also be removed again.

## ✨ Features

- Any number of shortcuts in one package, configured in one list
- Classic programs, **Store apps** (`shell:AppsFolder\<AppUserModelID>`) and **websites** (browser with URL as argument)
- Optional icon per shortcut
- `Ensure = "Absent"` removes a shortcut, for example after an app is retired
- Detection checks **target, arguments and icon**, not only whether the file exists. A changed or broken shortcut is fixed
- Shortcuts whose target is not installed are skipped, so no broken shortcuts and no endless remediation on devices without the app
- Runs as **SYSTEM**, no user interaction

## ⚙️ How it works

| Step | Script | What happens |
|---|---|---|
| 1 | Detect | For `Absent` shortcuts: not compliant if the `.lnk` exists |
| 2 | Detect | For `Present` shortcuts: skips the shortcut if the target doesn't exist and `$SkipIfTargetMissing` is `$true` |
| 3 | Detect | Not compliant if the `.lnk` is missing, or if target, arguments or the configured icon differ |
| 4 | Remediate | Removes `Absent` shortcuts |
| 5 | Remediate | Creates or overwrites `Present` shortcuts with target, arguments, working folder and icon |
| 6 | Remediate | Exit `0` if all shortcuts are done, exit `1` with the errors otherwise |

The shortcuts go to the Public Desktop, usually `C:\Users\Public\Desktop`.

## 📋 Requirements

| Requirement | Details |
|---|---|
| Windows | Windows 10 or Windows 11 |
| PowerShell | Windows PowerShell 5.1, 64-bit |
| Context | SYSTEM |

## 🔧 Configuration

| Parameter | Script | Default | Description |
|---|---|---|---|
| `$Shortcuts` | Both | PuTTY, Calculator, headsinthecloud.blog | List of shortcuts, see below. Must be the same in both scripts |
| `$SkipIfTargetMissing` | Both | `$true` | `$true` = skip shortcuts whose target doesn't exist. Must be the same in both scripts |

Each entry in `$Shortcuts`:

| Key | Required | Description |
|---|---|---|
| `Name` | Yes | File name of the shortcut without `.lnk`, this is the text under the icon |
| `TargetPath` | Yes | Program to start. Environment variables like `%ProgramFiles%` are allowed |
| `Arguments` | No | Arguments for the program, for example a URL or `shell:AppsFolder\<AppUserModelID>` |
| `IconLocation` | No | `<file>,<index>`, for example `%SystemRoot%\System32\shell32.dll,13`. Empty = icon of the target |
| `Ensure` | Yes | `Present` to create, `Absent` to remove |

The examples in the scripts, replace them with your own:

| Type | TargetPath | Arguments |
|---|---|---|
| Program | `%ProgramFiles%\PuTTY\putty.exe` | empty |
| Store app | `%SystemRoot%\explorer.exe` | `shell:AppsFolder\Microsoft.WindowsCalculator_8wekyb3d8bbwe!App` |
| Website | `%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe` | `https://headsinthecloud.blog` |

Get the AppUserModelID of a Store app on a test device:

```powershell
Get-StartApps | Where-Object Name -like "*Calculator*"
```

## 🚀 Deployment

Intune admin center > **Devices** > **Scripts and remediations** > **Remediations** > **Create**

| Setting | Value |
|---|---|
| Detection script file | `DesktopShortcuts_Detection.ps1` |
| Remediation script file | `DesktopShortcuts_Remediation.ps1` |
| Run this script using the logged-on credentials | No (SYSTEM) |
| Enforce script signature check | No |
| Run script in 64-bit PowerShell | Yes |
| Assignment | Device groups |
| Schedule | Daily |

Use one package per group of devices that need the same shortcuts, for example one for all devices and one for a department.

## 🧪 Testing

1. Adjust `$Shortcuts` in both scripts.
2. Run `DesktopShortcuts_Detection.ps1` in an elevated PowerShell. It returns `Not compliant: <Name> missing` for each shortcut whose app is installed.
3. Run `DesktopShortcuts_Remediation.ps1`. It returns `Remediation applied: <Name> created` (or `skipped, target not found`).
4. Check the Public Desktop. The shortcuts are there and start the app, Store app or website.
5. Change the target of one shortcut in its properties and run the detection again. It reports the different target, the remediation fixes it.
6. Set one entry to `Ensure = "Absent"` in both scripts and run detection and remediation. The shortcut is removed.

## 📝 Logging

The scripts write no log file. The output is in the Intune admin center, device status of the remediation (pre-remediation detection output and remediation output).

| Exit code | Meaning |
|---|---|
| `0` | Detect: all shortcuts match. Remediate: all shortcuts created, updated or removed |
| `1` | Detect: at least one shortcut is missing, different or should be removed. Remediate: at least one shortcut failed |

## ⚠️ Good to know

- **Users can't delete them.** Standard users can't delete shortcuts on the Public Desktop by default. With [FixDesktopDeletionRight](../FixDesktopDeletionRight) they can, but this remediation puts the shortcut back on the next run. Use `Absent` to remove a shortcut for good.
- **Store app icon.** Store app shortcuts start `explorer.exe`, so they show the Explorer icon unless you set `IconLocation`. A Store app has no classic icon file, so pick a matching `.ico` or a system icon.
- **Edge path.** On most x64 devices Edge is in `%ProgramFiles(x86)%\Microsoft\Edge\Application`. Check the path on your devices. With `$SkipIfTargetMissing` a wrong path just skips the shortcut.
- **Websites in the default browser.** To open a website in the user's default browser instead of Edge, a `.url` file is the better choice. This package creates `.lnk` shortcuts only.
- **OneDrive Known Folder Move** redirects the user's own desktop, not the Public Desktop. Public Desktop shortcuts are not synced to OneDrive.
- **Renaming.** If you change `Name`, the old shortcut stays. Add the old name as `Absent` entry for one rollout cycle.

## 📚 References

- [Blog: Desktop shortcuts via Intune Remediations](https://headsinthecloud.blog/2025/10/13/desktop-shortcuts-via-intune-remediations/)

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
