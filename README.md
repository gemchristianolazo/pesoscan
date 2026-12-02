# PesoScan

PesoScan is an Android Flutter app named **PesoScan** that recognizes Philippine peso bills and
coins using local YOLO oriented bounding-box (OBB) inference. Images and camera
frames are processed on the device; the app does not require a backend or
network API for inference.

The Android launcher uses the image in the repository root named
`Philippine Currency Scanner Icon.png`. Generated density-specific launcher
assets are stored under `app/android/app/src/main/res/mipmap-*`.

At startup, Android shows a dark navy native splash, followed by a branded
PesoScan loading screen while the active YOLO model is loaded once. The loading
screen displays `Smart Philippine Currency Detection` and reports model
initialization errors with a retry action.

## Repository layout

```text
pesoscan/
└── app/
    ├── assets/models/catalog.json        # Active model and denomination metadata
    ├── assets/models/pesoscan-v7/        # Current packaged model
    ├── lib/core/model_catalog/           # Manifest loading and validation
    ├── lib/main.dart                     # Scan UI and workflow composition
    ├── android/                          # Android project and permissions
    ├── pubspec.yaml                      # Flutter dependencies and assets
    └── test/widget_test.dart              # Widget smoke test
```

The Flutter project is in the `app` directory. Run Flutter commands from
`app`, unless a command explicitly references a path from the repository root.

## Architecture

PesoScan is a Flutter mobile app that runs YOLO oriented bounding box inference
locally on the device. It uses Android camera, photo, permission, gallery, and
sharing services; there is no backend or network inference service.

![PesoScan on-device architecture: camera or gallery input flows through Ultralytics preprocessing and TFLite inference to live smoothing, the local denomination manifest, and the UI.](docs/images/pesoscan-architecture.svg)

The UI and scan workflow currently live together in `app/lib/main.dart`.
Model metadata and denomination values come from the packaged catalog, while
the selected `.tflite` model is bundled into the app. The Ultralytics plugin
requests GPU inference by default and can fall back to CPU when the model or
device does not support the GPU path; confirm the active delegate on the target
device. Running totals are stored on-device; report files are written to app
documents and shared using Android's share sheet. The [detailed architecture
and component inventory](.github/modernize/assessment/engines/facts/architecture-diagram.md)
shows the technology stack and internal component relationships.

## Requirements

- Flutter 3.41.4 or a compatible Flutter SDK
- Dart 3.11.1 or compatible Dart SDK
- Android Studio or Android SDK command-line tools
- An Android device or emulator
- USB debugging enabled when using a physical device

The repository includes an iOS Runner scaffold, but only Android is currently
documented and release-tested. iOS support has not been verified.

## Model requirements

The active model is selected in `assets/models/catalog.json`. The packaged
PesoScan model is `assets/models/pesoscan-v7/model.tflite`. It is an OBB model
with the following expected characteristics:

- Input: `1024 x 1024 x 3`, RGB, BCHW
- Output: raw OBB detections
- Model task: oriented bounding box detection
- Model path in the manifest: `assets/models/pesoscan-v7/model.tflite`

The dimensions in the catalog document the model input; inference reads the
input tensor dimensions from the `.tflite` model itself.

Do not replace a model without updating its manifest. Denomination values are
not hardcoded in the screen; they are read from the active model entry in
`assets/models/catalog.json`. The current class-to-value mapping is:

| Class | Value |
| --- | ---: |
| `bill_50` | ₱50.00 |
| `bill_100` | ₱100.00 |
| `bill_200` | ₱200.00 |
| `bill_500` | ₱500.00 |
| `bill_1000` | ₱1,000.00 |
| `coin_025` | ₱0.25 |
| `coin_1` | ₱1.00 |
| `coin_5` | ₱5.00 |
| `coin_10` | ₱10.00 |
| `20` | ₱20.00 |

The model is already present in the repository at
`app/assets/models/pesoscan-v7/model.tflite`. If it is missing from a
checkout, restore the model from its original source or a backup; there is no
root-level `model.tflite` copy in this repository.

### Adding a new model

1. Create a new directory under `app/assets/models`, such as
   `app/assets/models/<new-model-id>`.
2. Place the exported `.tflite` file there and name it `model.tflite`.
3. Add a model object to `app/assets/models/catalog.json`.
4. Set `activeModelId` to the new model ID.
5. Register the new model path in `app/pubspec.yaml`.
6. Run `flutter pub get`, `flutter analyze`, and `flutter test`.

The replacement model must currently use oriented bounding boxes (`obb`) and
provide normalized OBB points compatible with `ultralytics_yolo`. Every class
must have a denomination entry in the manifest. Flutter assets are packaged at
build time, so a rebuilt APK is required after changing the model.

## Install dependencies

From the repository root:

```powershell
Set-Location .\app
flutter pub get
```

The main runtime packages are:

- `ultralytics_yolo` for local YOLO/OBB inference
- `camera` for camera support
- `image_picker` for gallery selection
- `permission_handler` for runtime permissions
- `gal` for saving PNG files to the device gallery
- `share_plus` for sharing report files through Android's share sheet
- `path_provider` for report storage
- `shared_preferences` for restoring the running total
- `intl` for peso totals and denomination formatting

## Run on an Android device

Connect a device with USB debugging enabled, then check that Flutter can see
it:

```powershell
Set-Location .\app
flutter devices
```

Run the app using the reported device ID:

```powershell
flutter run -d <device-id>
```

For example:

```powershell
flutter run -d emulator-5554
```

The first launch asks for camera and photo permissions. These permissions are
needed for live scanning, gallery selection, and saving annotated scans.

## Install a release APK

Build the release APK:

```powershell
Set-Location .\app
flutter build apk --release
```

The output is:

```text
app/build/app/outputs/flutter-apk/app-release.apk
```

Install it on a connected Android device with:

```powershell
adb install -r .\build\app\outputs\flutter-apk\app-release.apk
```

If `adb` is not on `PATH`, use the full path to the Android SDK platform
tools executable.

## App usage

### Live

The Live tab opens the camera and runs continuous OBB inference. Each detected
item is drawn as a rotated polygon with its class name and confidence. The
total and detected item count update as detections change. Use **View details**
in the summary card when you need the denomination breakdown.
Live labels use a bounded five-frame majority smoother to reduce flicker while
preserving the current frame's box geometry. The smoother is cleared whenever
live scanning stops or a new scan begins.

### Capture

Tap **Capture** to freeze the current camera frame and run still-image
inference. The result can be:

- **Scan again**: return to the live camera and capture a fresh frame
- **Add to Total**: add the current scan's value to the running total and
  immediately continue with another scan
- **Save to Gallery**: export the annotated result

### Running total

The running total lets you scan money across multiple images. After each
capture or gallery scan:

1. Review the current scan value.
2. Choose **Add to Total** to add it to the accumulated amount.
3. The app returns to live scanning so you can capture another image.
4. Repeat until all bills and coins have been scanned.
5. Use **Export & Share** beside **Running total** to export every scan added
   to the running total.

The current scan and running total are shown separately. A scan can only be
added once until it is rescanned. Use the reset icon beside **Running total**
to clear the accumulated amount and begin a new count. The running total is saved locally on the device and restored when the app
opens again. No account or network connection is required. Resetting it is
explicit.

### Gallery

Choose an existing image from the device gallery. The app runs inference once
and displays the detections, total, and save action. Denomination details are
hidden by default and can be expanded with **View details**.

### Export

Saved images include the model's annotations and a total banner. Files use the
following format:

```text
pesoscan_YYYYMMDD_HHMMSS.png
```

They are saved in the `PesoScan` gallery album.

Use **Export & Share** beside **Running total** to save a cumulative JSON and
CSV report under the app's documents directory in `reports/`, then open
Android's share sheet with both files. Choose an app or destination in the
share sheet to send or save the files. The local copies remain in app storage.
Each report includes the overall total and denomination counts, plus the
timestamp and detailed detections for every scan added to the total. Report
files use the format
`peso_scan_YYYYMMDD_HHMMSS.json` and `.csv`; each report includes the scan
detections, scan total, item count, and cumulative running total. Bounding
boxes are normalized `[x, y, width, height]` values, and detection angles are
in radians. Each scan timestamp is captured when the scan is made, so
exporting later preserves the original scan time. If a running total was saved
by an older app version, its amount is retained but its original detection
details cannot be recovered; the report marks that history as incomplete.

## Development workflow

Format the Dart code:

```powershell
dart format lib test
```

Run static analysis:

```powershell
flutter analyze
```

Run tests:

```powershell
flutter test
```

Run all three checks before submitting changes:

```powershell
dart format lib test
flutter analyze
flutter test
```

## Making changes safely

- Keep every model asset path in `pubspec.yaml` and `catalog.json` synchronized.
- Keep `YOLOTask.obb` when using this model. Changing it to ordinary detection
  can remove the rotation information needed by the overlay.
- Use `obbPointsNormalized` for rotated overlays. Do not replace it with an
  axis-aligned rectangle when OBB points are available.
- Update the model manifest and this README together when adding, removing, or
  renaming denominations.
- Keep inference local unless the project requirements explicitly change.
- Request permissions before accessing the camera, gallery, or save API.
- Preserve the annotated image when changing export behavior; exporting only
  the unannotated source image is not equivalent.

## Troubleshooting

### Flutter reports that plugins require symlink support

On Windows, enable Developer Mode:

```powershell
start ms-settings:developers
```

Enable **Developer Mode**, restart the terminal, and run:

```powershell
Set-Location .\app
flutter pub get
```

### Gradle daemon crashes or disappears during release builds

On computers with limited RAM, Gradle can fail with
`insufficient memory for the Java Runtime Environment` or
`Gradle build daemon disappeared unexpectedly`. The project uses a conservative
Gradle heap setting in `app/android/gradle.properties`. Close memory-heavy
applications and retry:

```powershell
Set-Location .\app
flutter clean
flutter pub get
flutter build apk --release
```

If the setting was changed locally, keep `org.gradle.jvmargs` at or below the
available system memory. Do not set it to `-Xmx8G` on a machine with 8 GB RAM
or less.

### The model cannot be loaded

Confirm the active model, file, and asset registration:

```powershell
Test-Path .\assets\models\pesoscan-v7\model.tflite
Select-String -Path .\assets\models\catalog.json -Pattern "activeModelId"
Select-String -Path .\pubspec.yaml -Pattern "assets/models/pesoscan-v7/model.tflite"
```

Then run:

```powershell
flutter clean
flutter pub get
flutter run
```

### Camera or gallery access was denied

Open the device's app settings and enable the required Camera and Photos or
Storage permissions. The app also provides an **Open settings** action after a
permission denial.

### No Android device appears

Run:

```powershell
flutter doctor
adb devices
```

Unlock the phone and accept the USB debugging prompt. For an emulator, start
it from Android Studio or the Android Emulator command-line tools.

## License and model provenance

Review the licenses for the Ultralytics Flutter plugin, the model, and any
training data before redistributing the app. The Flutter app loads the
`.tflite` model selected in `assets/models/catalog.json`; this repository does
not contain a `.pt` backup.
