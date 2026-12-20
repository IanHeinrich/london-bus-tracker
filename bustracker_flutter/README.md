# bustracker_flutter

The London Bus Tracker app, for Android and the web. Built with Stacked: each
feature under `lib/features/` holds its views and widgets with their view
models, and shared state lives in `lib/services/`.

With the server running ([local setup](../docs/local-setup.md)):

    flutter run --dart-define=SERVER_URL=http://localhost:8180

Run the tests:

    flutter test
