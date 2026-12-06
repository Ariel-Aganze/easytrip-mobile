# EasyTrip mobile

Flutter app for travellers (search, seats, Mobile Money, QR e-tickets, bookings,
reviews) and for boarding agents / operators (ticket scanning). Clean architecture
(data / domain / presentation), BLoC, GoRouter, Dio, get_it.

## Run
Requires **Flutter 3.22.3** (the version CI uses; `intl 0.19.0` is pinned to it).

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1   # Android emulator
flutter run --dart-define=API_BASE_URL=http://localhost:8000/api/v1  # iOS simulator
```
On a physical phone use your computer's LAN IP. For demo data, run
`python manage.py seed_demo --reset` in the backend (password `Demo-Passw0rd!`;
customer `+243 900000004`, agent `+243 900000003`).

## Navigation
All screens are GoRouter routes (`lib/core/router/`). Tabs: Search, Tickets,
Bookings, Account (profile, phone, password, notification preferences).
Boarding agents also get **Departures** (the day's trips, boarding progress and
passenger lists) and the ticket scanner. Deep-linkable: `/trips/:id?passengers=N`, `/tickets/:id`
(opens from the offline copy), `/bookings/:id`, `/payments/:id`.

## Offline tickets
Tickets are cached encrypted on the device after each successful load, so the QR
code shows at boarding without a signal; when online, opening a ticket refreshes
it (a scanned ticket shows as used). The cache is wiped on logout.

## Times and language
Trip times are shown in the departure city's local time (`departure_local`),
whatever the phone's time zone (`lib/core/utils/city_time.dart`). The app starts
in the phone's language (EN/FR), remembers the toggle, and sends it as
`Accept-Language` so API messages match.

## Tests
```bash
flutter analyze
flutter test                         # unit + widget tests
LIVE_API=1 flutter test test/live    # contract test against a running backend + seed_demo

# Full booking journey on an emulator (backend running with seed_demo, mock payments):
flutter test integration_test -d emulator-5554 \
  --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
```
The device test logs in, searches, picks a seat, pays (it signs the mock
provider's webhook with the dev secret), opens the QR ticket, has an agent scan
it, and checks the ticket then shows as used.

## Release
- **Android signing:** create `android/key.properties` (gitignored) pointing at your
  upload keystore — see the comment at the top of `android/app/build.gradle`.
  Without it, release builds fall back to the debug key (fine locally, rejected by Play).
- **Push notifications:** add Firebase (`google-services.json`,
  `GoogleService-Info.plist`, `firebase_messaging`) and send the FCM token with
  `NotificationsRepository.registerDevice`. The backend side is ready.
- **App icons / splash:** generated from the in-app logo (`AppLogo`, brand green)
  by `flutter test tool/generate_app_icons_test.dart`; re-run it after changing the
  logo or colour and commit the PNGs. Android: adaptive icon + splash (incl.
  Android 12+); iOS: AppIcon set (no alpha) + launch screen.
