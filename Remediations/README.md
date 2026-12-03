# 🩹 Intune Remediations

Detection and remediation script pairs for **Intune Remediations**. Every folder has its own README with what the package does, the Intune settings, how to test it and what to watch out for.

## 📦 Remediations

| Remediation | Description | Runs as |
|---|---|---|
| [🛡️ AdobeSecureScoreSettings](./AdobeSecureScoreSettings) | Adobe Acrobat and Reader DC lockdown settings for Secure Score: Flash off, JavaScript off, Protected Mode on | SYSTEM |
| [🔐 AutoAcceptSsoPermission](./AutoAcceptSsoPermission) | Accepts the EEA single sign-on prompt ("Continue to sign in?") automatically for Entra ID accounts, reports devices without the July 2026 update | SYSTEM |
| [🔎 CompanyPortalSearchShortcut](./CompanyPortalSearchShortcut) | English-named Company Portal shortcut, so Start search finds "Intune" and "Company Portal" on non-English clients<br><img src="CompanyPortalSearchShortcut/images/start-search-company.png" alt="Start search finds the Company Portal" width="360"> | SYSTEM |
| [🖥️ DesktopShortcuts](./DesktopShortcuts) | Creates, fixes or removes shortcuts on the Public Desktop for programs, Store apps and websites, skips apps that are not installed | SYSTEM |
| [⚡ DisableFastStartup](./DisableFastStartup) | Turns off Windows Fast Startup, so shut down is a full shutdown and uptime resets, reports if a policy forces it on | SYSTEM |
| [🌐 DisableNetBIOS](./DisableNetBIOS) | Disables NetBIOS over TCP/IP on all active, physical network adapters with IP enabled | SYSTEM |
| [⭐ EdgeManagedFavorites](./EdgeManagedFavorites) | Merges the Edge managed favorites of several remediations into one favorites tree, per device (HKLM) or per user (HKCU) | SYSTEM, HKCU set pair as signed-in user |
| [🔧 EnsureServicesRunning](./EnsureServicesRunning) | Sets a list of services to Automatic or Automatic (Delayed Start) and starts them | SYSTEM |
| [🗑️ FixDesktopDeletionRight](./FixDesktopDeletionRight) | Lets standard users delete shortcuts that installers put on the Public Desktop (only "Delete subfolders and files") | SYSTEM |
| [🔒 FixUnquotedServicePaths](./FixUnquotedServicePaths) | Puts quotes around unquoted service paths with spaces, keeps arguments and logs old and new values | SYSTEM |
| [🔌 NetConfigOperators](./NetConfigOperators) | Adds the signed-in Entra user to Network Configuration Operators on selected devices (Entra device group, or user group plus assignment filter), a second pair removes users when the assignment no longer applies | SYSTEM |
| [🔄 RebootReminder](./RebootReminder) | Modern reboot popup with countdown after X days uptime, enforces the reboot<br><img src="RebootReminder/images/popup-dark.png" alt="RebootReminder popup in dark mode" width="360"> | SYSTEM |
| [📼 RemoveWMPLegacy](./RemoveWMPLegacy) | Turns off the optional feature Windows Media Player Legacy, checks the feature state instead of the path and never forces a restart | SYSTEM |
| [📘 RestrictChmToIntranet](./RestrictChmToIntranet) | Limits HTML Help (.chm) files to the local computer and the Local intranet zone, in the 64-bit and 32-bit registry view | SYSTEM |
| [🔑 SecureBootCertUpdate](./SecureBootCertUpdate) | Opts in to the Microsoft managed Secure Boot certificate update, plus a detection-only check for the Windows UEFI CA 2023 | SYSTEM |
| [🏷️ ShowFileExtensions](./ShowFileExtensions) | Shows file extensions for known file types in File Explorer | Signed-in user |
| [👁️ ShowHiddenFiles](./ShowHiddenFiles) | Shows hidden files and folders in File Explorer, protected OS files stay hidden | Signed-in user |
| [💳 SmartCardRemovalPolicyService](./SmartCardRemovalPolicyService) | Sets the Smart Card Removal Policy service to Automatic (Delayed Start) and starts it | SYSTEM |
| [⬅️ TaskbarAlignmentLeft](./TaskbarAlignmentLeft) | Aligns the Windows 11 taskbar to the left for the signed-in user | Signed-in user |

## 🚀 Deployment basics

1. Intune admin center > **Devices** > **Scripts and remediations** > **Remediations** > **Create**
2. Upload `<Name>_Detection.ps1` as detection script and `<Name>_Remediation.ps1` as remediation script. Packages with more than one pair add the pair name, for example `<Name>_<Pair>_Detection.ps1`, so the files of a pair stay next to each other.
3. Use the settings from the README of the package. Unless noted otherwise: logged-on credentials **No** (SYSTEM), signature check **No**, 64-bit PowerShell **Yes**, schedule **Daily**.
4. Adjust the **Parameters** block at the top of the scripts first. Values that must be the same in both scripts are marked in the README.
   Every package that stores something on the device uses `$CompanyName` (default `CompanyName`). Set it to your company name, the scripts then use `HKLM:\SOFTWARE\<CompanyName>\<Package>` and `%ProgramFiles%\<CompanyName>\<Package>`.
5. Test on one device or a pilot group before you assign it broadly.

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
