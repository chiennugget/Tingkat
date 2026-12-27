# Tingkat

An iPhone app for logging what you eat, from chicken rice to teh C, and seeing how it adds up. It's free, and your diary stays on your phone unless you turn on cloud backup.

It's named after the tingkat, the stacked lunch box used to carry home-cooked meals.

## What it does

- **Singapore hawker food:** about 90 dishes, with portion, oil level and add-ons to adjust. This works offline.
- **Restaurants and packaged food:** search menu items from Singapore chains, or scan a barcode.
- **Quick logging:** your usual foods for each meal, saved meals, and copying meals.
- **Goals:** daily calories, protein, carbs and fat, with a calculator to suggest them.
- **Weight:** a trend line that evens out daily water changes, and an estimated date for reaching your goal.
- **Progress:** calories over time, the week's budget, and your real maintenance calories worked out from what you log.
- **Backups:** save your diary to a file, or turn on cloud backup in Settings.

The numbers are estimates to help you track, not medical advice.

## Install

You need an iPhone with **iOS 27 or newer** and [SideStore](https://sidestore.io), which signs the app with your own Apple Account ([how to install SideStore](https://docs.sidestore.io)).

1. In SideStore, open **Sources**, tap **+** and paste:

   ```
   https://github.com/chiennugget/calorie-tracker/releases/latest/download/apps.json
   ```

2. Open the **Tingkat** source and tap **Get**. New versions then show up in SideStore as updates.

If adding the source doesn't work, download `Tingkat.ipa` from the [latest release](https://github.com/chiennugget/calorie-tracker/releases/latest) and open it in SideStore, under **My Apps**, with **+**.

With a free Apple Account, apps stop opening after 7 days. Use **Refresh All** in SideStore once a week to keep Tingkat working.

## Moving from the Caltrack website

1. On the website, export a backup from **Settings**.
2. Send the file to your iPhone, for example with AirDrop or iCloud Drive.
3. On Tingkat's first screen, tap **Restore a Backup**, then **From a File**. If you've already started a diary, use **Settings → Import and Export → Import Backup**, which replaces it.

If you use cloud backup on the website, choose **From Cloud Backup** instead and sign in with the same email.

## Your data

- Your diary is kept on your iPhone. There's no account unless you turn on cloud backup.
- **Cloud backup** is optional. It stores a copy of your diary under your email address in the Supabase database run by this project's owner.
- **Online food search** sends what you type, or the barcode you scan, to that database and to [Open Food Facts](https://world.openfoodfacts.org).

## What's in this repo

| Folder | What it is |
|---|---|
| [`tingkat-code/ios`](tingkat-code/ios) | The iPhone app (SwiftUI). Its project and scheme still use the earlier name, Caltrack |
| [`tingkat-code/supabase`](tingkat-code/supabase) | The database and server code for cloud backup and food search |
| [`tingkat-code/nutrition-db`](tingkat-code/nutrition-db) | The restaurant nutrition data and the scripts that build it |
| [`tingkat-code/docs`](tingkat-code/docs) | How to set up cloud backup and restaurant search |
| [`oldversion`](oldversion) | The original Caltrack website, still live at [chiennugget.github.io/calorie-tracker](https://chiennugget.github.io/calorie-tracker/) |

## Build it yourself

You need a Mac with Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

1. Set up your own Supabase project with the [cloud backup guide](tingkat-code/docs/cloud-backup.md), and put its two public values in `tingkat-code/ios/.env.local`.
2. Build the unsigned app. The two values are the version and the build number:

   ```bash
   cd tingkat-code/ios
   scripts/build_ipa.sh 0.1.0 1
   ```

   The app is saved as `dist/Tingkat.ipa`.

To run the tests for the diary rules, use `swift test` in `tingkat-code/ios/CaltrackCore`.

Merging a change under `tingkat-code/ios` to `main` builds a new version and publishes it as a release.
