# Sunbird Bar Style Contract

This document specifies the contract for bar styles in Sunbird. Every style author or automated agent adding a new bar style must follow these rules.

## Location & Structure

Each style is an independent folder under `modules/bar/styles/`:

```
modules/bar/styles/
├── <id>/
│   └── Style.qml         # Required style entry point
├── styles.js             # Registry of all available styles
└── README.md             # This document
```

The style identifier `<id>` must match:
1. The folder name under `modules/bar/styles/<id>/`.
2. The `id` field in `modules/bar/styles/styles.js`.
3. The value stored in `Config.bar.style`.

## Entry Point Contract (`Style.qml`)

Every style must provide `Style.qml` as its root entry point:

1. **Root Type**:
   The root element of `Style.qml` should be a `Scope` (from `import Quickshell`).
2. **Required Screen Property**:
   Must declare:
   ```qml
   required property ShellScreen screen
   ```
   The bar switcher (`modules/bar/Bar.qml`) instantiates `Style.qml` per-screen via `Variants` over `Quickshell.screens` and passes `screen` when loading.
3. **Window Creation**:
   A style creates **ALL** of its own windows for the assigned `screen`:
   - Visual bar surfaces (`PanelWindow` with `screen: root.screen`).
   - Exclusive zone / reservation windows if needed (`exclusionMode: ExclusionMode.Normal`, `exclusiveZone: ...`, `mask: Region {}`).
4. **Lifecycle & Destruction**:
   When switching styles or disabling the bar, the loader unloads `Style.qml`. All windows and reservations created by that style are automatically destroyed. Styles must clean up any external resources, timers, or signal handlers in `Component.onDestruction` if applicable.

## Registry (`styles.js`)

Add your style entry to `styles` in `modules/bar/styles/styles.js`:

```javascript
{
    id: "<id>",
    name: "<Human-Readable Name>",
    description: "<Short summary of the style>"
}
```

## Example Style

```qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components

Scope {
    id: root

    required property ShellScreen screen

    PanelWindow {
        id: barWindow
        screen: root.screen
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: Tokens.bar.height
        color: Theme.surface

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "sunbird-bar"

        StyledText {
            anchors.centerIn: parent
            text: Time.timeString
            color: Theme.onSurface
        }
    }
}
```
