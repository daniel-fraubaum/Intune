# 🛍️ BlockStoreAppDownloads

**Turn off the Store application** blocks the Microsoft Store app. Users found the way around it quickly: they open **apps.microsoft.com** in the browser, click **Download** and get a small installer that installs the app without the Store app. The Store policy doesn't stop that.

This guide closes the gap with policies only: the Store app is turned off, and **apps.microsoft.com** is blocked in Edge, Chrome and Firefox. Store app updates and Store apps deployed by Intune keep working.

## ✨ What you get

- The Microsoft Store app is blocked, users see a message that the Store is turned off by their organization
- **apps.microsoft.com** is blocked in Microsoft Edge, Google Chrome and Mozilla Firefox
- Installed Store apps, including the built-in Windows apps, **keep updating** in the background
- Store apps you deploy with Intune still install
- No firewall rule, no script, no AppLocker

## ⚙️ How it works

| Layer | Policy | Blocks |
|---|---|---|
| Store app | **Turn off the Store application** | Opening the Microsoft Store app and installing from it |
| Edge | **Block access to a list of URLs** | `apps.microsoft.com` in Edge |
| Chrome | **Block access to a list of URLs** | `apps.microsoft.com` in Chrome |
| Firefox | **Website Filter** (Firefox ADMX) | `apps.microsoft.com` in Firefox |

### Why not the firewall

Blocking the Store endpoints in the firewall or proxy also breaks the background updates of Store apps and the built-in Windows apps. The browser policies only block the website, the Store infrastructure keeps working.

## 📋 Requirements

| Requirement | Details |
|---|---|
| Windows edition | **Enterprise or Education** for the Store policy. On Windows Pro the setting **Turn off the Store application** is ignored, only the browser blocks work |
| Edge / Chrome | Settings Catalog, no extra files |
| Firefox | Firefox ADMX templates imported in Intune (Imported Administrative templates). See [UpdateImportedADMX](../../ADMX/UpdateImportedADMX) for handling ADMX versions |

## 🚀 Deployment

### Policy 1: Turn off the Store app

Intune admin center > **Devices** > **Configuration** > **Create** > Windows 10 and later > **Settings catalog**

| Setting | Value |
|---|---|
| Category | **Administrative Templates** > **Windows Components** > **Store** |
| Setting | **Turn off the Store application** |
| Value | **Enabled** |
| Assignment | Device groups |

Leave **Turn off Automatic Download and Install of updates** (Microsoft App Store > **Allow apps from the Microsoft app store to auto update**) on **Not configured** or allowed, otherwise Store apps stop updating.

### Policy 2: Block apps.microsoft.com in the browsers

Intune admin center > **Devices** > **Configuration** > **Create** > Windows 10 and later > **Settings catalog**

| Browser | Category | Setting | Value |
|---|---|---|---|
| Microsoft Edge | **Microsoft Edge** | **Block access to a list of URLs** | `apps.microsoft.com` |
| Google Chrome | **Google** > **Google Chrome** | **Block access to a list of URLs** | `apps.microsoft.com` |

Firefox: Intune admin center > **Devices** > **Configuration** > **Create** > Windows 10 and later > Templates > **Imported Administrative templates**

| Setting | Value |
|---|---|
| Path | **Firefox** > **Website Filter** > **Block websites from being visited** |
| Value | `*://apps.microsoft.com/*` |

Edge and Chrome take a host name and block the host with all paths. Firefox uses **match patterns** (`scheme://host/path`), so the plain host name is not enough there.

If you already have a URL block list in Edge or Chrome, add `apps.microsoft.com` to the existing policy instead of creating a second one, two policies with the same list setting conflict.

## 🧪 Testing

1. Assign both policies to a test device on Windows Enterprise or Education and sync it.
2. Open the Microsoft Store app. It shows that the Store is blocked by your organization.
3. Open `https://apps.microsoft.com` in Edge, Chrome and Firefox. Each browser shows a blocked page.
4. Check the policies in the browsers: `edge://policy`, `chrome://policy`, `about:policies`. `URLBlocklist` and `WebsiteFilter` show `apps.microsoft.com`.
5. Check that Store apps still update: **Settings** > **Apps** > **Installed apps**, a Store app like Calculator or Photos gets new versions over the next days. Store apps assigned in Intune still install.

## ⚠️ Good to know

- **Windows Pro.** The Store policy is only supported on Enterprise and Education. On Pro, users can still open the Store app. The browser blocks still stop the website download.
- **winget.** Users can still search and install Store apps with `winget` from the command line. Don't turn off **Enable App Installer Microsoft Store Source** to stop it: Intune uses this source to deploy Store apps, and Microsoft recommends to leave it enabled. If `winget` is a real risk, App Control for Business or AppLocker is the tool for it.
- **Other browsers.** The guide covers Edge, Chrome and Firefox. Brave, Opera and others need their own policy, or should not be allowed on the device at all.
- **Downloaded installers.** An installer that a user downloaded before the block, or copied from another device, still runs. Only App Control or AppLocker prevent that.
- **Private store.** **Only display the private store within the Microsoft Store app** also blocks the Store app, but still allows `winget` access to the Store. Microsoft recommends **Turn off the Store application** instead.

## 📚 References

- [Configure access to the Microsoft Store app](https://learn.microsoft.com/windows/configuration/store/)
- [Common Store policy settings and their impact on Microsoft Store apps in Intune](https://learn.microsoft.com/intune/app-management/deployment/add-microsoft-store#common-store-policy-settings-and-their-impact-on-microsoft-store-apps)
- [Microsoft Edge policy URLBlocklist](https://learn.microsoft.com/deployedge/microsoft-edge-policies/urlblocklist)
- [Blog: Blocking Store app downloads on Windows 11, the browser trick](https://headsinthecloud.blog/2025/10/30/blocking-store-app-downloads-on-windows-11-the-browser-trick/)

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
