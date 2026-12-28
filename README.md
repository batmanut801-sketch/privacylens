# PrivacyLens

A free, on-device viewer for Apple's App Privacy Report. Import the `.ndjson` export and get clear, searchable privacy insights.

No accounts. No cloud. No analytics. No ads. No paywall. No in-app purchases. Everything stays on the iPhone.

## What it does

1. **Reports** — import Apple's App Privacy Report `.ndjson` export from Files, from the PrivacyLens folder in Files, or straight from the Share sheet. A progress indicator shows while big files load. Reports are kept in Application Support as JSON summaries; the import history stays across launches.
2. **Overview** — apps seen, sensors and permissions used, unique domains contacted, tracking domains seen, plus top tracking domains and most active apps.
3. **Apps** — apps sorted by activity with sensors, domain counts and a review flag. Search box. App detail shows sensors with counts per day, domains grouped by site (subdomains sit under their site, expandable), tracking badges, network hits and a daily activity timeline.
4. **Time** — pick a day or an hour range and see which apps were active, which sensors were touched and which domains were contacted.
5. **Search** — search any domain, subdomain, IP address, URL or app name and see which apps contacted it.
6. **Compare** — pick two reports or two time ranges and see new sensors or permissions, new domains, new tracking domains and big activity spikes.
7. **Review** — an "Apps to review" list that flags an app only for a meaningful change since the previous report: a new sensor or permission, a new domain, a new tracking domain, or a big activity spike. Mark apps Reviewed or Ignored; marks are stored locally.
8. **Settings** — short About screen with where the data comes from and how the on-device analysis works.

(The Time, Compare, Review and Settings screens are under the **More** tab.)

## Where to get the file

On iPhone: **Settings > Privacy & Security > App Privacy Report**. Turn it on if needed, then export the report and choose PrivacyLens in the Share sheet, or save it to Files and import it in the Reports tab. You can also drop `.ndjson` files into **On My iPhone > PrivacyLens** in the Files app.

## File format

Apple's export is JSON Lines: one JSON object per line. PrivacyLens accepts:

- `access` records (sensors and permissions: `category`, `accessor.identifier`, `kind`, `timeStamp`, `identifier`)
- `networkActivity` records (`domain`, `bundleID`, `firstTimeStamp`, `timeStamp`, `hits`, `domainType`, `url`, `ipAddress`, `context`)
- `appActivity` records (app enters or exits the foreground, becomes active)

The parser is tolerant: camelCase and snake_case keys both work, the bundle id can be under `bundleID`, `bundleId`, `bundle_identifier`, `appInfo.bundleIdentifier`, `app`, `accessor.identifier` and similar names, malformed lines are skipped, and unknown record types are ignored. A tracking domain is a domain flagged by Apple (`domainType` 1) or by an explicit tracker flag/type.

## Build

The GitHub Actions workflow `.github/workflows/build.yml` runs on `workflow_dispatch`, archives the app with `xcodebuild archive` and `CODE_SIGNING_ALLOWED=NO`, packages an unsigned `PrivacyLens.ipa`, and publishes a release tagged with the app version `1.0.<run_number>` and the asset `PrivacyLens.ipa`.

- Bundle id: `com.frankie.privacylens`
- Share extension: `com.frankie.privacylens.ShareExtension`
- iOS 17 or later, iPhone, SwiftUI, no third-party dependencies

## Sample data

`samples/sample.ndjson` is a small hand-written sample in Apple's format, with camelCase and snake_case variants, a malformed line and an unknown record type. `samples/make_icon.py` generates the app icon.

## License

MIT. See [LICENSE](LICENSE).

## Support

I'm here helping the community and would appreciate your help. Venmo me at <https://venmo.com/u/Frank-Contreras-80>
