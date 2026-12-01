<p align="center">
  <img src="https://www.heliumedu.com/img/helium-logo.png" alt="Helium" width="300" />
  <br />
  <img src="https://www.heliumedu.com/img/og-default.png" alt="Helium - Student Planner" width="800" />
</p>

---

[**Helium**](https://www.heliumedu.com) is a free, color-coded online student planner for classes, homework, grades, and notes.

<p align="center">
  <a href="https://apps.apple.com/us/app/helium-student-planner/id6758323154"><img src="https://www.heliumedu.com/img/ios-badge.png" alt="Download on the App Store" height="50" /></a>
  &nbsp;
  <a href="https://play.google.com/store/apps/details?id=com.heliumedu.heliumapp"><img src="https://www.heliumedu.com/img/play-badge.png" alt="Get it on Google Play" height="50" /></a>
</p>

<p align="center">
  <a href="https://www.patreon.com/alexdlaird/membership"><img src="https://www.heliumedu.com/img/support-patreon.png" alt="Support on Patreon" height="30" /></a>
</p>

---

# Helium Frontend

[![Build](https://img.shields.io/github/actions/workflow/status/inertlabs/frontend/build.yml)](https://github.com/inertlabs/frontend/actions/workflows/build.yml)
[![Code Quality](https://app.codacy.com/project/badge/Grade/89c62152871f424e8d619be7a4d9ab50)](https://app.codacy.com/gh/inertlabs/frontend/dashboard?utm_source=gh&utm_medium=referral&utm_content=&utm_campaign=Badge_grade)
![GitHub License](https://img.shields.io/github/license/inertlabs/frontend)

The `frontend` for Helium - Student Planner, including mobile and web deployments.

## Prerequisites

- Dart & Flutter
- Android or iOS Emulator
- ChromeDriver (for Integration Tests)

## Development

To build development versions of the app for Android and iOS, execute:

```sh
make build-android
make build-ios
```

To run a development version of the app for `web`, execute:

```sh
make run-devserver
```

Before commits are made, be sure to also run the checks and tests.

```sh
make check
make test
make test-integration
```

When running a local `web` version of the project but hitting `prod` APIs, CORS will need to be disabled
by passing a flag like `--web-browser-flag=--disable-web-security` to Flutter so it starts the browser with this
disabled.

### Platform API

The backend `platform` API is served from a separate repository and can be found [here](https://github.com/inertlabs/platform#readme).
If `platform` has been provisioned and is running locally, and you would like to run the frontend against the local
backend instead of production, run with `--dart-define PROJECT_API_HOST=http://localhost:8000`, or use `PROJECT_API_HOST=http://localhost:8000 make run-devserver`.

Note that to reach `localhost` from within an Android emulator, use `10.0.2.2` instead.

## Building Against Your Own Platform

Build variables are passed to Flutter by the [`Makefile`](Makefile) (`RELEASE_ARGS`). The `platform` the app talks
to is set at build time, with `PROJECT_API_HOST`. To serve the web app against your own
[`platform`](https://github.com/inertlabs/platform#self-hosting), pass its URL when building:

```sh
make build-web PROJECT_API_HOST=https://helium-api.example.edu
```

Or, for the Docker image, `--build-arg PROJECT_API_HOST=https://helium-api.example.edu`. Without it, the Docker
image derives the API host from its own by replacing `app.` with `api.`, so a host without `app.` (like
`helium.example.edu`) would call itself; `make build-web` without it targets `http://localhost:8000`.

Google, Apple, and Microsoft sign-in go through Firebase. To offer them:

- Create your own Firebase project and regenerate `lib/firebase_options.dart` with
  `flutterfire configure --project=<your-project>` (`make firebase-config` targets Helium's)
- Set the same project's service account on your `platform`
- Update the Firebase config in `web/firebase-messaging-sw.js` (web push)
- Set `FIREBASE_AUTH_DOMAIN` when building; otherwise the web app derives it by replacing `app.` with `auth.` in
  its own host, and the mobile apps use Helium's

The sign-in and sign-up screens only show the providers your `platform` lists in `/info/`, so without Firebase only
email and password sign-in appears.

The mobile apps use the same build variables, but publishing them also means your own app IDs (in place of
`com.heliumedu.heliumapp`), Firebase config files (`ios/Runner/GoogleService-Info.plist`,
`android/app/google-services.json`), app-link domains (`ios/Runner/Runner.entitlements`,
`android/app/src/main/AndroidManifest.xml`) and their verification files (`web/.well-known/`), signing, and store
accounts.

## Local Docker (Web)

The web app can be built and served locally in Docker as a static SPA on port `--web-port=8080`.

```sh
make
```

The Docker image serves the built Flutter web assets on `http://localhost:8080`.

## Translations

Translations are done on [Crowdin](https://crowdin.com/project/heliumedu); to help, see
[`TRANSLATING.md`](TRANSLATING.md). New UI strings go in `lib/l10n/app_en.arb`, with an `@` description only when
the text alone doesn't make its use clear.
