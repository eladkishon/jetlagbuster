fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## iOS

### ios iphone

```sh
[bundle exec] fastlane ios iphone
```

Build a development IPA and install it on the paired iPhone

### ios register

```sh
[bundle exec] fastlane ios register
```

Register the app in App Store Connect (idempotent)

### ios submit

```sh
[bundle exec] fastlane ios submit
```

Upload metadata + screenshots, then submit the latest TestFlight build for App Store review

### ios upload_screenshots

```sh
[bundle exec] fastlane ios upload_screenshots
```

Upload screenshots + metadata only (no review submission)

### ios frame

```sh
[bundle exec] fastlane ios frame
```

Frame all iPhone screenshots with device frames + titles

### ios watch_shots

```sh
[bundle exec] fastlane ios watch_shots
```

Boot Apple Watch sim, install app with --seed-demo, capture screenshots

### ios beta

```sh
[bundle exec] fastlane ios beta
```

Build and upload to TestFlight

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
