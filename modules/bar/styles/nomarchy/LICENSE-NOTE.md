# Nomarchy Bar Style — License & Porting Notes

## Origin

Ported from Ryoku's bar styles collection:
`shell/modules/bar/barstyles/nomarchy/`

Upstream origin: Omarchy quattro shell (https://github.com/basecamp/omarchy) at commit `d9b970dd`.
Copyright (c) 37signals LLC and Omarchy contributors.

## License

MIT License. Upstream license is preserved in `LICENSE`. Upstream notices are in `NOTICE`.

## Architectural Changes in Sunbird Port

1. **Sunbird Bar Contract**:
   - Implemented `Style.qml` as a `Scope` declaring `required property ShellScreen screen`.
   - Host `Host.qml` is instantiated per-desktop on the primary screen.
   - Bar panels and layer surfaces use layer shell namespace `sunbird-bar`.
   - Screen geometry and monitors track `Config.bar.monitors` and Quickshell screens.

2. **Toolkit & Singletons (`Commons` and `Ui`)**:
   - Bundled the Omarchy/Ryoku `Commons` (`Color`, `Border`, `Style`, `Util`, `IpcRegistry`) and `Ui` component kit (`BarWidget`, `WidgetButton`, `Panel`, `BorderSurface`, `StageFramedLayer`, `ScreenMoveRemap`, `KeyboardPanel`, `OverlayWindow`, etc.) directly into the style directory.
   - Created `Singletons/` adapters (`Wm.qml`, `Tokens.qml`, `I18n.qml`, `OsdFeed.qml`, `Flags.qml`, `PowerProfiles.qml`) bridging Sunbird's native services (`qs.services.Hypr`, `qs.theme.Theme`, `qs.theme.Tokens`, `qs.services.Brightness`, `qs.services.Notifications`).

3. **Window Management & IPC**:
   - Replaced Ryoku WM calls with `qs.services.Hypr` workspace and window actions.
   - Preserved internal Omarchy plugin scanning and bundled plugin registry (`plugins/bar`, `plugins/panels/*`, `plugins/notifications`, `plugins/menu`, etc.).
