# TestFlight setup (GRI-501)

Uploads are opt-in on the release branch `claude/vigilant-archimedes-7a83kc`. The domain harness and any requested simulator tests must pass. The unsigned device build runs independently.

Everything below works in Safari on the iPad; no Mac is needed. It takes about 20 minutes, once.

## 1. The bundle ID

The bundle ID is the app's permanent identity: notebooks stay with it across updates. Grimoire uses **`com.primo.grimoire`** (chosen 14 December 2026). It is set in two files, `project.yml` (used for TestFlight) and `Grimoire.swiftpm/Package.swift` (used by Swift Playgrounds); keep them the same. Do not change it after the first TestFlight install, or the iPad treats the result as a different app with an empty library.

## 2. Register the bundle ID

[developer.apple.com/account](https://developer.apple.com/account) → **Certificates, IDs & Profiles** → **Identifiers** → **+** → **App IDs** → **App** → Continue.

- Description: `Grimoire`
- Bundle ID: **Explicit**, `com.primo.grimoire`
- Capabilities: leave the defaults

Continue → Register. While you are on this site, open **Membership details** and copy your **Team ID** (10 characters) for step 5.

## 3. Create the app in App Store Connect

[appstoreconnect.apple.com](https://appstoreconnect.apple.com) → **Apps** → **+** → **New App**.

- Platforms: **iOS**
- Name: `Grimoire`. App Store names are unique. If it is taken, use something like `Grimoire Notebook`. This is only the store name; the Home Screen still shows Grimoire.
- Primary language: your choice
- Bundle ID: the one from step 2
- SKU: any private label, for example `grimoire`
- User access: Full Access

Nothing else in the app record is needed for TestFlight.

## 4. Create an App Store Connect API key

App Store Connect → **Users and Access** → **Integrations** → **App Store Connect API** → **Team Keys**. The first time, the Account Holder has to request API access; Apple grants it straight away.

**+** → Name: `GitHub TestFlight` → Access: **Admin** → Generate.

Admin is required: CI signs with an Apple-managed (cloud) distribution certificate, so no certificate file is kept anywhere, and only Admin keys may use those.

- **Download API Key**. The `.p8` file can be downloaded only once. Keep it in Files.
- Copy the **Key ID** shown in the key's row.
- Copy the **Issuer ID** shown above the list.

## 5. Add four GitHub secrets

GitHub → the `NoteDrawer` repository → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**, once for each:

| Secret | Value |
|---|---|
| `APPLE_TEAM_ID` | Team ID from step 2 |
| `ASC_KEY_ID` | Key ID from step 4 |
| `ASC_ISSUER_ID` | Issuer ID from step 4 |
| `ASC_KEY_P8` | The whole text of the `.p8` file, including the `-----BEGIN PRIVATE KEY-----` and `-----END PRIVATE KEY-----` lines |

To copy the `.p8` text on the iPad: in Files, rename a copy to `AuthKey.txt`, open it, Select All, Copy. Delete the `.txt` copy afterwards.

Secrets are encrypted by GitHub, are never printed in logs, and are not available to pull requests from forks.

## 6. Turn on automatic installs

1. Install **TestFlight** from the App Store on the iPad.
2. App Store Connect → Grimoire → **TestFlight** → **Internal Testing** → **+** → create a group (for example `Me`), add yourself, and keep **Enable automatic distribution** on.
3. After the first build arrives, accept the invitation in TestFlight, install Grimoire, then on its TestFlight page turn on **Automatic Updates**.

## 7. First upload

Open **Actions → Build → Run workflow**, select the release branch and check **Upload to TestFlight**. The simulator checkbox is independent. Both default to off. For a push, include `[testflight]` in the head commit message to request an upload. The TestFlight job runs after the tests (about 10 minutes; add about 25 if the simulator suite is ticked or the commit message contains `[simulator]`) and reports the build number, for example `0.2.0 (97.41.1)`: the package build number, the CI run and the attempt. Apple then processes the build, usually within 30 minutes, and TestFlight installs it.

Until the four secrets exist, the TestFlight job only reports that it is not configured.

## Notes

- **Builds expire after 90 days.** Each new upload replaces the previous one, so this matters only during a long pause.
- **Notebooks made in Swift Playgrounds stay in Playgrounds.** The TestFlight app has its own storage. Export a backup from the Playgrounds version and import it into the TestFlight app to move them.
- **Export compliance.** The app declares that it uses no non-exempt encryption (`ITSAppUsesNonExemptEncryption = NO`), so builds do not stop to ask.
- **Privacy manifest.** `AppSupport/PrivacyInfo.xcprivacy` declares no tracking and no collected data, and gives the reasons for the two required-reason APIs the app uses (UserDefaults and system uptime).
- **Internal only.** Builds are marked for internal testing, so they skip Beta App Review. Sharing with outside testers needs a review and is not configured.

## When the upload fails

The job summary on GitHub lists the export errors.

| Message | Fix |
|---|---|
| `No profiles for '…' were found` or `bundle identifier … not available` | The bundle ID in `project.yml` does not match step 2, or the key is not Admin. |
| The same message naming `com.primo.grimoire.widgets` | The widgets (E14) have their own bundle ID. Signing normally registers it; if not, add it as in step 2 (Explicit, `com.primo.grimoire.widgets`) and run the upload again. |
| `Cloud signing permission error` | Regenerate the key with Admin access (step 4) and update the two key secrets. |
| `No suitable application records were found` | The App Store Connect app (step 3) is missing or uses another bundle ID. |
| `The bundle version must be higher than the previously uploaded version` | Raise `bundleVersion` in `Package.swift` (and `CURRENT_PROJECT_VERSION` in `project.yml`). |
| `ASC_KEY_P8 must be the full contents of the .p8 file` | Paste the whole file, including the BEGIN and END lines. |
