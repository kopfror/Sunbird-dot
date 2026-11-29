pragma ComponentBehavior: Bound

import QtQuick
import "./crosshair"
import "./discord"
import "./floatingImage"
import "./fpsLimiter"
import "./gamePerformance"
import "./notes"
import "./notifications"
import "./resources"
import "./volumeMixer"

DelegateChooser {
    role: "identifier"
    DelegateChoice { roleValue: "crosshair"; Crosshair {} }
    DelegateChoice { roleValue: "floatingImage"; FloatingImage {} }
    DelegateChoice { roleValue: "fpsLimiter"; FpsLimiter {} }
    DelegateChoice { roleValue: "resources"; Resources {} }
    DelegateChoice { roleValue: "gamePerformance"; GamePerformance {} }
    DelegateChoice { roleValue: "notes"; Notes {} }
    DelegateChoice { roleValue: "discord"; Discord {} }
    DelegateChoice { roleValue: "volumeMixer"; VolumeMixer {} }
    DelegateChoice { roleValue: "notifications"; Notifications {} }
}
