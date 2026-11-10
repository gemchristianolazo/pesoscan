# Current project structure

```text
pesoscan/
├── README.md
├── app/
│   ├── assets/models/pesoscan-v7/model.tflite
│   ├── lib/main.dart
│   ├── test/widget_test.dart
│   ├── pubspec.yaml
│   ├── pubspec.lock
│   └── android/ios/linux/macos/web/windows/
└── app/assets/models/catalog.json
```

## Source ownership today

`app/lib/main.dart` contains:

- application theme and root widget
- model path and class-to-peso mapping
- `YOLO` and `YOLOViewController` lifecycle
- camera and photo permission requests
- image picker workflow
- live, capture, retake, and rescan workflows
- conversion from plugin maps to `YOLOResult`
- total and denomination breakdown calculation
- annotated image export and gallery persistence
- camera/result layout and navigation
- OBB polygon painting

This is a high-coupling structure: a model change, a platform permission change,
or a visual change all require editing the same stateful screen.

## Recommended structure

```text
app/
├── assets/
│   └── models/
│       ├── catalog.json
│       └── pesoscan-v7/
│           ├── model.tflite
│           └── manifest.json
├── lib/
│   ├── main.dart
│   ├── app/
│   │   ├── app.dart
│   │   ├── app_theme.dart
│   │   └── dependencies.dart
│   ├── core/
│   │   ├── export/
│   │   ├── inference/
│   │   ├── model_catalog/
│   │   ├── money/
│   │   └── permissions/
│   └── features/scanning/
│       ├── data/
│       ├── domain/
│       └── presentation/
└── test/
    ├── core/
    └── features/scanning/
```

The replacement workflow should be: add or replace a model directory, update
one manifest/catalog entry, run validation, then build. The UI must not know
class names, monetary values, or model filenames.
