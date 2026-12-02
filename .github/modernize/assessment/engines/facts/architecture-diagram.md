# Architecture Diagram

PesoScan is a Flutter mobile app that runs YOLO oriented bounding box inference locally on the device. It uses Android system services for camera, photo selection, permissions, gallery saves, and sharing; there is no backend or network inference service.

## Application Architecture

<!-- mermaid-checked: safe labels, quoted edge labels, closed subgraphs, unique ids -->
```mermaid
flowchart LR
    subgraph Inputs["Inputs"]
        Camera["Camera frames"]
        Gallery["Gallery image"]
    end
    subgraph OnDevice["On-device Flutter app"]
        Preprocess["Ultralytics preprocessing"]
        Model["TFLite OBB model"]
        Runtime["GPU preferred, CPU fallback"]
        Smoother["Five-frame temporal smoother"]
        Manifest["Local class and value manifest"]
        UI["Detection overlay and peso totals"]
    end

    Camera -->|"live frames"| Preprocess
    Gallery -->|"still image"| Preprocess
    Preprocess -->|"letterbox and normalize"| Model
    Model -->|"runs through"| Runtime
    Runtime -->|"live detections"| Smoother
    Smoother -->|"stable live detections"| Manifest
    Runtime -->|"still detections"| Manifest
    Manifest -->|"classes and peso values"| UI
```

### Technology Stack Summary

| Layer | Technology | Version | Purpose |
| --- | --- | --- | --- |
| App framework | Flutter Material 3 | 3.41.4 (documented compatible version) | Mobile UI and application runtime |
| Language | Dart | ^3.11.1 | App implementation |
| Inference | `ultralytics_yolo`, LiteRT, and YOLO OBB | 0.6.15; model 7.0.0 | Native preprocessing and on-device detection; GPU preferred with CPU fallback |
| Camera | `camera` and `YOLOView` | 0.11.2+1 | Camera preview, frames, and capture |
| Gallery input | `image_picker` | 1.2.1 | Select an image for scanning |
| Permissions | `permission_handler` | 12.0.1 | Request camera and photo access |
| Image output | `gal` and Flutter `dart:ui` | 2.3.1 | Render and save annotated scans |
| Totals storage | `shared_preferences` | 2.5.0 | Restore running totals and scan history |
| Report files | `path_provider` | 2.1.5 | Locate app documents directory |
| Report sharing | `share_plus` | ^13.3.1 | Share generated JSON and CSV reports |
| Formatting | `intl` | 0.20.2 | Format currency and file timestamps |

### Data Storage & External Services

The app loads model metadata from `assets/models/catalog.json` and the selected
TFLite model from packaged Flutter assets. The Ultralytics plugin handles
letterboxing and normalization before inference. GPU inference is requested by
default; device and model compatibility determine whether LiteRT uses the GPU
or falls back to CPU, so actual delegate placement should be checked on the
target device. The app stores running-total counts and
scan history in `SharedPreferences`, writes JSON and CSV reports to the app's
documents directory, and saves annotated PNGs to the device gallery. Camera,
photo selection, permission prompts, and report sharing use Android platform
services. Scan images and inference results are processed locally; no remote
API, database server, or network inference service is used.

### Key Architectural Decisions

- Inference runs on-device with the packaged YOLO OBB model; camera and still
  image flows share the same model instance.
- `ModelCatalog` owns active model selection and denomination metadata, keeping
  class-to-value mappings out of the scan result presentation.
- `ScanHome` currently coordinates UI state and device integrations, while
  counting, live smoothing, and report serialization have small core helpers.

## Component Relationships

<!-- mermaid-checked: safe labels, quoted edge labels, closed subgraphs, unique ids -->
```mermaid
flowchart LR
    subgraph cPresentation["Presentation"]
        cStartup["StartupScreen"]
        cScan["ScanHome"]
        cSummary["Total and summary widgets"]
        cOverlay["Frame overlay and detection painter"]
    end
    subgraph cWorkflow["Scan workflow"]
        cCatalog["ModelCatalog and ModelConfig"]
        cSmoother["TemporalDetectionSmoother"]
        cRunning["RunningTotal"]
    end
    subgraph cExport["Export"]
        cExporter["ScanReportExporter"]
    end

    cStartup -->|"loads active configuration"| cCatalog
    cStartup -->|"opens after model initialization"| cScan
    cCatalog -->|"provides model and denominations"| cScan
    cScan -->|"smooths live results"| cSmoother
    cSmoother -->|"returns stable detections"| cScan
    cScan -->|"adds and resets counts"| cRunning
    cScan -->|"builds report data"| cExporter
    cScan -->|"updates totals"| cSummary
    cScan -->|"shows scan image and boxes"| cOverlay
```

### Component Inventory

| Component | Layer | Type | Responsibility |
| --- | --- | --- | --- |
| `StartupScreen` | Presentation | Stateful widget | Loads the active model configuration and YOLO model before opening scanning |
| `ScanHome` | Presentation and workflow | Stateful screen | Owns live, capture, and gallery flows; coordinates inference, permissions, persistence, totals, and exports |
| `_TotalBanner` and `_SummaryCard` | Presentation | Widgets | Display current and running totals, breakdowns, and report actions |
| `_FrameWithOverlay` and `_DetectionPainter` | Presentation | Image view and custom painter | Display still images and draw normalized OBB detections |
| `ModelCatalog` | Workflow and configuration | Static loader | Reads the active model entry from the bundled catalog |
| `ModelConfig` | Workflow and configuration | Configuration model | Validates model settings and maps detection classes to denominations |
| `TemporalDetectionSmoother` | Workflow | Detection processor | Stabilizes live class labels across a bounded frame window |
| `RunningTotal` | Workflow | Counting helper | Adds, restores, resets, and values denomination counts |
| `ScanReportExporter` | Export and data access | Report serializer | Writes running-total report data as JSON and CSV under app documents |
