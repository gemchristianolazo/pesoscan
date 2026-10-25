# Technology stack

| Area | Current implementation | Boundary implication |
| --- | --- | --- |
| UI | Flutter Material 3 | Keep widgets platform-neutral and theme-driven |
| Language | Dart 3.11.1 | Use sealed/domain types and immutable value objects where practical |
| Runtime | Flutter 3.41.4 | Keep platform integrations behind services |
| Inference | `ultralytics_yolo` 0.6.15 | Wrap `YOLO`, `YOLOView`, and plugin map parsing |
| Camera | `camera` 0.11.2+1 plus `YOLOView` | Keep controller lifecycle in a scan runtime service |
| Image input | `image_picker` 1.2.1 | Expose a platform-neutral image source interface |
| Permissions | `permission_handler` 12.0.1 | Centralize permission state and recovery |
| Export | `gal` 2.3.1 and Flutter `dart:ui` | Keep rendering and gallery persistence separate |
| Formatting | `intl` 0.20.2 | Keep currency formatting out of detection/domain objects |
| Packaging | Flutter assets in `pubspec.yaml` | Register the catalog and every packaged model asset |

## Constraints

- The current plugin expects a packaged asset path and an explicit
  `YOLOTask.obb`; the catalog must resolve to those values.
- A replacement model must preserve OBB output compatibility unless the
  inference adapter is intentionally expanded.
- Flutter assets are compile-time packaged. A phone cannot discover an
  arbitrary `.tflite` copied after installation without a separate file
  import/download feature.
- The `.pt` training artifact is not a runtime dependency and should remain
  outside the app asset bundle.
