# modules/

Visible UI lives here, one folder per module, e.g.

```
modules/bar/          Bar.qml (PanelWindow per screen), widgets/...
modules/launcher/
modules/notifications/  popups + history panel
modules/osd/
```

Each module imports the base layer (`qs.config`, `qs.theme`, `qs.services`,
`qs.components`) and is instantiated from `shell.qml`. If a module folder gets a
`qmldir`, list every file in it (see the root README).
