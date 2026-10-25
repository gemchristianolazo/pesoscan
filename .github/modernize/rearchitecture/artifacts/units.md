# Unit inventory

The current code has one physical Dart file, but the following behavioral units
are independently testable and should become separate boundaries.

## `app-shell`

Creates the Material app, theme, and root route.

## `scan-workflow`

Coordinates model readiness, mode selection, capture, gallery selection,
rescanning, retaking, and current scan state.

## `model-runtime`

Loads the selected model, owns plugin lifecycle, receives live results, and
normalizes plugin maps.

## `permission-gateway`

Requests camera/photos access and exposes a settings recovery action.

## `money-calculator`

Maps accepted class names to denominations, calculates totals, and creates a
structured breakdown.

## `export-service`

Renders or receives an annotated image, adds the total banner, and saves to the
device gallery.

## `scan-presenter`

Displays camera/image content, OBB polygons, labels, totals, actions, loading,
empty, and error states.
