pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower

// Battery state from UPower's display device and the power-profiles-daemon
// profile (both native modules).
Singleton {
    id: root

    readonly property UPowerDevice device: UPower.displayDevice

    // False on desktops without a battery; all other values are then neutral.
    readonly property bool present: (device?.ready ?? false) && device.isPresent && device.type === UPowerDeviceType.Battery
    // 0..100 (UPower's percentage property is 0..1 in this module)
    readonly property real percent: present ? device.percentage * 100 : 100
    readonly property bool onBattery: UPower.onBattery
    readonly property bool charging: present && device.state === UPowerDeviceState.Charging
    readonly property bool full: present && device.state === UPowerDeviceState.FullyCharged
    // "Unknown" | "Charging" | "Discharging" | "Empty" | "FullyCharged" |
    // "PendingCharge" | "PendingDischarge" | "NoBattery"
    readonly property string state: present ? (_states[device.state] ?? "Unknown") : "NoBattery"
    // Watts; positive while discharging or charging depending on driver.
    readonly property real changeRate: present ? device.changeRate : 0
    // Seconds until empty (discharging) or full (charging); 0 when unknown.
    readonly property real timeRemaining: !present ? 0 : charging ? device.timeToFull : device.timeToEmpty
    readonly property string timeRemainingText: _fmtTime(timeRemaining)
    readonly property string iconName: device?.iconName ?? ""

    readonly property bool low: present && !charging && percent <= 15
    readonly property bool critical: present && !charging && percent <= 5

    // "PowerSaver" | "Balanced" | "Performance"
    readonly property string powerProfile: _profiles[PowerProfiles.profile] ?? "Balanced"
    readonly property bool hasPerformanceProfile: PowerProfiles.hasPerformanceProfile
    readonly property list<string> availableProfiles: hasPerformanceProfile ? ["PowerSaver", "Balanced", "Performance"] : ["PowerSaver", "Balanced"]

    // Accepts "PowerSaver" | "Balanced" | "Performance" (also "power-saver",
    // "balanced", "performance").
    function setPowerProfile(name: string): bool {
        const key = name.toLowerCase().replace(/[-_ ]/g, "");
        const map = {
            powersaver: PowerProfile.PowerSaver,
            balanced: PowerProfile.Balanced,
            performance: PowerProfile.Performance
        };
        if (!(key in map) || (key === "performance" && !hasPerformanceProfile))
            return false;
        PowerProfiles.profile = map[key];
        return true;
    }
    function cyclePowerProfile(): void {
        const list = availableProfiles;
        setPowerProfile(list[(list.indexOf(powerProfile) + 1) % list.length]);
    }

    function snapshot(): var {
        return {
            present: present,
            percent: Math.round(percent),
            state: state,
            charging: charging,
            onBattery: onBattery,
            timeRemaining: Math.round(timeRemaining),
            timeRemainingText: timeRemainingText,
            changeRate: Math.round(changeRate * 100) / 100,
            powerProfile: powerProfile
        };
    }

    // Enum -> stable identifier (the modules' toString() returns display text).
    readonly property var _states: ({
            [UPowerDeviceState.Unknown]: "Unknown",
            [UPowerDeviceState.Charging]: "Charging",
            [UPowerDeviceState.Discharging]: "Discharging",
            [UPowerDeviceState.Empty]: "Empty",
            [UPowerDeviceState.FullyCharged]: "FullyCharged",
            [UPowerDeviceState.PendingCharge]: "PendingCharge",
            [UPowerDeviceState.PendingDischarge]: "PendingDischarge"
        })
    readonly property var _profiles: ({
            [PowerProfile.PowerSaver]: "PowerSaver",
            [PowerProfile.Balanced]: "Balanced",
            [PowerProfile.Performance]: "Performance"
        })

    function _fmtTime(sec: real): string {
        if (!sec || sec <= 0)
            return "";
        const h = Math.floor(sec / 3600);
        const m = Math.round((sec % 3600) / 60);
        return h > 0 ? `${h}h ${m}m` : `${m}m`;
    }
}
