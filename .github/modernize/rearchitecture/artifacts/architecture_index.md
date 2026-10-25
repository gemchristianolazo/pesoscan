# PesoScan architecture index

## Scope

This analysis covers the Flutter application under `app/`. It is based on the
current source and configuration, not on a proposed rewrite.

## Current entry points

| Entry point | Source | Observable behavior |
| --- | --- | --- |
| App startup | `app/lib/main.dart:28` | Creates the Material app and opens the scan screen |
| Live scanning | `app/lib/main.dart:339` | Opens the camera and receives continuous OBB results |
| Still capture | `app/lib/main.dart:137` | Captures a camera frame, predicts, pauses the camera |
| Gallery scan | `app/lib/main.dart:114` | Picks an image and predicts on it |
| Save/export | `app/lib/main.dart:198` | Adds a total banner and saves an image to the gallery |
| Permission recovery | `app/lib/main.dart:92` | Requests camera/photos and can open app settings |

## Current architecture

The application is a single-screen Flutter presentation/application layer.
`_ScanHomeState` owns model construction, permissions, inference, detection
filtering, totals, export rendering, navigation state, and error messages.
`_DetectionPainter` is the only extracted rendering component.

## Recommended target boundaries

1. `core/model_catalog`: model manifests, validation, active-model selection.
2. `core/inference`: a stable inference interface and normalized domain results.
3. `core/money`: denomination mapping and total/breakdown calculation.
4. `core/permissions`: camera/photo permission abstraction.
5. `core/export`: annotated image and total-banner export.
6. `features/scanning`: scan state/controller and mode-specific workflows.
7. `features/scanning/presentation`: camera, result, summary, and empty/error UI.
8. `app/`: theme, routing, dependency composition, and app startup.

## Priority

The model catalog and domain result types are the highest-value first step.
They remove the hardcoded model/value coupling without changing the user
experience. Extracting the state controller and export service should follow.
Visual redesign should be done after those seams exist so live, capture, and
gallery modes share the same result components.
