# Pyra

A Python IDE for Android. Real CPython 3.12 runs inside the app through
Chaquopy, so `print`, `numpy`, `pandas`, `matplotlib`, `tkinter` checks and
`pip` all go to a real interpreter — nothing is simulated.

- Editor: syntax highlighting, line numbers, error underlines from pyflakes,
  problem list, autopep8 formatting, tab/indent handling, symbol bar.
- Console: a run page with a live log, stdin support, stop, copy-all.
- Packages: 15,000 project index plus live pypi.org lookups; installs real
  pure-Python wheels into the app.
- Settings: light/dark, five editor palettes, font size, tab size, toggles.

Build: `flutter build apk --release --target-platform android-arm64`.
CI builds the arm64 APK and publishes it to the `apk-latest` release.

## License

Pyra's original source code is available under the [MIT License](LICENSE),
Copyright (c) 2026 Desha (Mostafa Desha). Bundled components, their notices,
and trademarks retain their own terms. Pyra is not affiliated with the Python
Software Foundation. The unmodified Python logo in About identifies the
bundled Python runtime; it is not Pyra's icon.
