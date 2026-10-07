# PesoScan

PesoScan is an Android Flutter app that recognizes Philippine peso bills and
coins using local YOLO oriented bounding-box (OBB) inference. Images and camera
frames are processed on the device; the app does not require a backend or
network API for inference.

## Repository layout

```text
pesoscan/
├── pesoscanV1.pt                         # Original PyTorch model (backup)
├── pesoscanV1.tflite                     # Exported LiteRT/TFLite model
└── app/
    ├── assets/models/pesoscanV1.tflite   # Model packaged into the app
    ├── lib/main.dart                     # App UI, inference, totals, export
    ├── android/                          # Android project and permissions
    ├── pubspec.yaml                      # Flutter dependencies and assets
    └── test/widget_test.dart              # Widget smoke test
```

The Flutter project is in the `app` directory. Run Flutter commands from
`app`, unless a command explicitly references a path from the repository root.

## Requirements

- Flutter 3.41.4 or a compatible Flutter SDK
- Dart 3.11.1 or compatible Dart SDK
- Android Studio or Android SDK command-line tools
- An Android device or emulator
- USB debugging enabled when using a physical device

The app currently targets Android. iOS support is not configured as part of
this project.

## Model requirements

The packaged model is `assets/models/pesoscanV1.tflite`. It is an OBB model
with the following expected characteristics:

- Input: `640 x 640 x 3`, RGB, BCHW
- Output: raw OBB detections
- Model task: oriented bounding box detection
- Model path in Dart: `assets/models/pesoscanV1.tflite`

Do not replace the model with a model that has different class indices without
also updating the `_values` map in `lib/main.dart`. The current class-to-value
mapping is:

| Class | Value |
| --- | ---: |
| `bill_50` | ₱50.00 |
| `bill_100` | ₱100.00 |
| `bill_200` | ₱200.00 |
| `bill_500` | ₱500.00 |
| `bill_1000` | ₱1,000.00 |
| `coin_005` | ₱0.05 |
| `coin_025` | ₱0.25 |
| `coin_1` | ₱1.00 |
| `coin_5` | ₱5.00 |
| `coin_10` | ₱10.00 |
| `20` | ₱20.00 |

The model is already present in the repository at
`app/assets/models/pesoscanV1.tflite`. If it is missing in a new checkout,
copy it before running Flutter:

```powershell
Copy-Item .\pesoscanV1.tflite .\app\assets\models\pesoscanV1.tflite -Force
```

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
total and denomination breakdown update as detections change.

### Capture

Tap **Capture** to freeze the current camera frame and run still-image
inference. The result can be:

- **Retake**: return to the live camera
- **Scan Again**: run inference again on the same frame
- **Save to Gallery**: export the annotated result

### Gallery

Choose an existing image from the device gallery. The app runs inference once
and displays the detections, total, breakdown, and save action.

### Export

Saved images include the model's annotations and a total banner. Files use the
following format:

```text
pesoscan_YYYYMMDD_HHMMSS.png
```

They are saved in the `PesoScan` gallery album.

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

- Keep the model asset path in `pubspec.yaml` and `_modelPath` in
  `lib/main.dart` synchronized.
- Keep `YOLOTask.obb` when using this model. Changing it to ordinary detection
  can remove the rotation information needed by the overlay.
- Use `obbPointsNormalized` for rotated overlays. Do not replace it with an
  axis-aligned rectangle when OBB points are available.
- Update the `_values` map and this README together when adding, removing, or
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

### The model cannot be loaded

Confirm the file exists and that the asset registration is present:

```powershell
Test-Path .\assets\models\pesoscanV1.tflite
Select-String -Path .\pubspec.yaml -Pattern "assets/models/pesoscanV1.tflite"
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
training data before redistributing the app. The `.pt` file is retained as a
backup and is not loaded by the Flutter application.
