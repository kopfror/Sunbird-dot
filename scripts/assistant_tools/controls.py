"""Tools to control the computer: sound, mic, brightness, Bluetooth, Wi-Fi,
media playback, night light, Do Not Disturb, power profile, and screen DPMS.

Every tool returns the new (or current) state in plain words, never uses sudo,
and reports missing commands clearly instead of failing hard.
"""

import json
import os
import re
import shutil
import subprocess
import time

from ._util import _ipc, _run

GUIDE = (
    "Use the computer control tools (volume, mic, brightness, bluetooth, wifi, media, "
    "night_light, do_not_disturb, power_profile, screen_off) for sound, microphone, screen "
    "brightness, Bluetooth, Wi-Fi, media playback, night light, Do Not Disturb, power mode, "
    "and turning the screen off — instead of run_command or set_setting. "
    "They handle both English and Arabic requests (volume/الصوت, mic/المايك, brightness/السطوع, "
    "Bluetooth/البلوتوث, Wi-Fi/الواي فاي, media/الموسيقى, night light/الوضع الليلي, "
    "Do Not Disturb/عدم الإزعاج, power profile/وضع الطاقة)."
)

DPMS_OFF_CMD = ["hyprctl", "dispatch", 'hl.dsp.dpms({ action = "off" })']

_POWER_ALIASES = {
    "power-saver": "power-saver",
    "powersaver": "power-saver",
    "power_saver": "power-saver",
    "saver": "power-saver",
    "eco": "power-saver",
    "battery": "power-saver",
    "balanced": "balanced",
    "normal": "balanced",
    "default": "balanced",
    "performance": "performance",
    "perf": "performance",
    "high": "performance",
}

_MEDIA_ALIASES = {
    "play": "play",
    "resume": "play",
    "pause": "pause",
    "toggle": "toggle",
    "play-pause": "toggle",
    "play_pause": "toggle",
    "playpause": "toggle",
    "next": "next",
    "skip": "next",
    "previous": "previous",
    "prev": "previous",
    "back": "previous",
    "status": "status",
    "info": "status",
    "current": "status",
}


# --- helpers ----------------------------------------------------------------

def _missing(cmd, purpose, pkg=""):
    if shutil.which(cmd):
        return ""
    hint = f" ({pkg})" if pkg else ""
    return f"Cannot {purpose}: '{cmd}'{hint} is not installed."


def _safe_run(cmd, timeout=15):
    try:
        return _run(cmd, timeout=timeout)
    except FileNotFoundError:
        return 127, "", f"command not found: {cmd[0]}"
    except subprocess.TimeoutExpired:
        return 124, "", f"timed out running {cmd[0]}"


def _sunbird_config():
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    path = os.path.join(base, "sunbird", "config.json")
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def _set_sunbird_config(key, value):
    raw = json.dumps(value)
    res = _ipc("sunbird", "setConfig", key, raw)
    if res.startswith("error"):
        raise RuntimeError(res)
    return res


def _parse_bool(val, allow_toggle=False):
    if val is None:
        return None
    if isinstance(val, bool):
        return val
    if isinstance(val, (int, float)):
        return bool(val)
    if isinstance(val, str):
        s = val.strip().lower()
        if s in ("", "none", "null"):
            return None
        if allow_toggle and s == "toggle":
            return "toggle"
        if s in ("true", "1", "yes", "on", "enable", "enabled", "mute", "muted"):
            return True
        if s in ("false", "0", "no", "off", "disable", "disabled", "unmute", "unmuted"):
            return False
    raise ValueError(f"expected true or false, got {val!r}")


def _parse_number(val, name):
    if val is None or val == "":
        return None
    if isinstance(val, bool):
        raise ValueError(f"{name} must be a number")
    if isinstance(val, (int, float)):
        return float(val)
    s = str(val).strip().rstrip("%").strip()
    try:
        return float(s)
    except ValueError:
        raise ValueError(f"{name} must be a number, got {val!r}")


def _parse_step_change(val, step_pct):
    if val is None or val == "":
        return None
    if isinstance(val, str):
        s = val.strip().lower()
        if s in ("up", "raise", "louder", "brighter", "+"):
            return float(step_pct)
        if s in ("down", "lower", "quieter", "dimmer", "-"):
            return -float(step_pct)
    return _parse_number(val, "change")


def _radio_policy(args):
    """Turning Wi-Fi or Bluetooth OFF asks first; turning ON or reading is auto."""
    if not isinstance(args, dict) or "on" not in args or args.get("on") is None:
        return "auto"
    try:
        on = _parse_bool(args.get("on"))
    except ValueError:
        return "ask"
    return "ask" if on is False else "auto"


# --- audio (wpctl) ----------------------------------------------------------

def _wpctl_get(target):
    code, out, err = _safe_run(["wpctl", "get-volume", target], 10)
    if code != 0:
        detail = (err or out).strip() or "PipeWire is not reachable"
        return None, False, detail
    m = re.search(r"Volume:\s*([0-9]+(?:\.[0-9]+)?)", out)
    if not m:
        return None, False, f"unexpected wpctl output: {out.strip()}"
    pct = int(round(float(m.group(1)) * 100))
    muted = "[MUTED]" in out
    return pct, muted, ""


def volume(args):
    miss = _missing("wpctl", "control volume", "WirePlumber")
    if miss:
        return miss

    services = _sunbird_config().get("services") or {}
    try:
        max_vol = max(0.0, float(services.get("audioMaxVolume", 1.0)))
    except (TypeError, ValueError):
        max_vol = 1.0
    try:
        step_pct = max(1, int(round(float(services.get("audioStep", 0.05)) * 100)))
    except (TypeError, ValueError):
        step_pct = 5
    max_pct = int(round(max_vol * 100))

    level = _parse_number(args.get("level"), "level")
    change = _parse_step_change(args.get("change"), step_pct)
    mute = _parse_bool(args.get("mute"), allow_toggle=True)

    cur_pct, cur_muted, err = _wpctl_get("@DEFAULT_AUDIO_SINK@")
    if err:
        return f"Could not read volume: {err}."

    changed = False
    clamped = False

    if level is not None or change is not None:
        raw_target = level if level is not None else (cur_pct + change)
        target = int(round(max(0.0, min(float(max_pct), raw_target))))
        clamped = raw_target > max_pct
        code, out, cerr = _safe_run(
            ["wpctl", "set-volume", "-l", f"{max_vol:.2f}", "@DEFAULT_AUDIO_SINK@", f"{target / 100:.2f}"],
            10,
        )
        if code != 0:
            return f"Could not change volume: {(cerr or out).strip() or 'wpctl failed'}."
        changed = True

    if mute is not None:
        arg = "toggle" if mute == "toggle" else ("1" if mute else "0")
        code, out, cerr = _safe_run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", arg], 10)
        if code != 0:
            return f"Could not change mute state: {(cerr or out).strip() or 'wpctl failed'}."
        changed = True

    new_pct, new_muted, err = _wpctl_get("@DEFAULT_AUDIO_SINK@")
    if err:
        return f"Could not verify new volume: {err}."

    verb = "is now" if changed else "is"
    state = f"Volume {verb} {new_pct}%"
    if new_muted:
        state += " (muted)"
    if clamped:
        state += f" (capped at Sunbird's {max_pct}% limit)"
    return state + "."


def mic(args):
    miss = _missing("wpctl", "control the microphone", "WirePlumber")
    if miss:
        return miss

    mute = _parse_bool(args.get("mute"), allow_toggle=True)
    changed = False
    if mute is not None:
        arg = "toggle" if mute == "toggle" else ("1" if mute else "0")
        code, out, cerr = _safe_run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", arg], 10)
        if code != 0:
            return f"Could not change microphone mute state: {(cerr or out).strip() or 'wpctl failed'}."
        changed = True

    pct, muted, err = _wpctl_get("@DEFAULT_AUDIO_SOURCE@")
    if err:
        return f"Could not read microphone state: {err}."

    verb = "is now" if changed else "is"
    status = "muted" if muted else "unmuted"
    return f"Microphone {verb} {status} (input volume {pct}%)."


# --- brightness (brightnessctl) ---------------------------------------------

def _backlight_info():
    """Matches services/Brightness.qml: brightnessctl -l -m -c backlight."""
    code, out, err = _safe_run(["brightnessctl", "-l", "-m", "-c", "backlight"], 10)
    if code != 0 and not out.strip():
        return None, None, (err or out).strip()
    for line in out.splitlines():
        fields = line.split(",")
        if len(fields) >= 5 and fields[1] == "backlight":
            try:
                cur = int(fields[2])
                maximum = int(fields[4])
            except ValueError:
                continue
            if maximum > 0:
                pct = int(round(cur * 100 / maximum))
                return fields[0], pct, ""
    return None, None, ""


def brightness(args):
    miss = _missing("brightnessctl", "control screen brightness")
    if miss:
        return miss

    device, cur_pct, err = _backlight_info()
    if not device:
        if err:
            return f"No controllable laptop backlight was found ({err})."
        return "No controllable laptop backlight device was found (external monitors are not supported)."

    services = _sunbird_config().get("services") or {}
    try:
        step_pct = max(1, int(round(float(services.get("brightnessStep", 0.05)) * 100)))
    except (TypeError, ValueError):
        step_pct = 5

    level = _parse_number(args.get("level"), "level")
    change = _parse_step_change(args.get("change"), step_pct)

    if level is None and change is None:
        return f"Screen brightness is {cur_pct}%."

    raw_target = level if level is not None else (cur_pct + change)
    # Match services/Brightness.qml: floor at 1% so the screen never goes fully dark.
    target = int(round(max(1.0, min(100.0, raw_target))))
    clamped_low = raw_target < 1

    code, out, cerr = _safe_run(["brightnessctl", "-q", "-d", device, "set", f"{target}%"], 10)
    if code != 0:
        return f"Could not set screen brightness: {(cerr or out).strip() or 'brightnessctl failed'}."

    _, new_pct, _ = _backlight_info()
    shown = new_pct if new_pct is not None else target
    note = " (minimum 1% so the screen stays visible)" if clamped_low else ""
    return f"Screen brightness is now {shown}%{note}."


# --- Bluetooth (bluetoothctl) -----------------------------------------------

def _bt_state():
    code, out, err = _safe_run(["bluetoothctl", "show"], 10)
    text = (out + "\n" + err).strip()
    if "No default controller available" in text:
        return None, [], "No Bluetooth adapter was found."
    if code != 0 and "Powered:" not in out:
        return None, [], f"Could not read Bluetooth state: {text or 'bluetoothctl failed'}."
    powered = None
    for line in out.splitlines():
        s = line.strip()
        if s.startswith("Powered:"):
            powered = s.split(":", 1)[1].strip().lower() == "yes"
            break
    if powered is None:
        return None, [], "No Bluetooth adapter was found."
    connected = []
    if powered:
        ccode, cout, _ = _safe_run(["bluetoothctl", "devices", "Connected"], 10)
        if ccode == 0:
            for line in cout.splitlines():
                parts = line.strip().split(None, 2)
                if len(parts) == 3 and parts[0] == "Device":
                    connected.append(parts[2])
    return powered, connected, ""


def bluetooth(args):
    miss = _missing("bluetoothctl", "control Bluetooth", "bluez-utils")
    if miss:
        return miss

    on = _parse_bool(args.get("on"))
    changed = False

    if on is not None:
        wanted = "on" if on else "off"
        code, out, err = _safe_run(["bluetoothctl", "power", wanted], 15)
        combined = (err or out).strip()
        if code != 0 and on and ("rfkill" in combined.lower() or "blocked" in combined.lower()):
            if shutil.which("rfkill"):
                _safe_run(["rfkill", "unblock", "bluetooth"], 10)
                code, out, err = _safe_run(["bluetoothctl", "power", "on"], 15)
                combined = (err or out).strip()
        if code != 0:
            return f"Could not turn Bluetooth {wanted}: {combined or 'bluetoothctl failed'}."
        changed = True
        # Keep Sunbird's remembered preference in sync (services/Bluetooth.qml).
        if shutil.which("qs"):
            try:
                _set_sunbird_config("services.bluetoothOn", on)
            except Exception:
                pass
        # BlueZ may take a moment to settle the adapter power state.
        for _ in range(5):
            powered, connected, st_err = _bt_state()
            if st_err or powered is on:
                break
            time.sleep(0.2)
    else:
        powered, connected, st_err = _bt_state()

    if st_err:
        return st_err

    verb = "is now" if changed else "is"
    if not powered:
        return f"Bluetooth {verb} off."
    if connected:
        return f"Bluetooth {verb} on (connected: {', '.join(connected)})."
    return f"Bluetooth {verb} on (no devices connected)."


# --- Wi-Fi (nmcli) ----------------------------------------------------------

def _nmcli_split(line):
    return [p.replace(r"\:", ":") for p in re.split(r"(?<!\\):", line)]


def _wifi_state():
    code, out, err = _safe_run(["nmcli", "radio", "wifi"], 10)
    if code != 0:
        return None, "", "", f"Could not read Wi-Fi state: {(err or out).strip() or 'nmcli failed'}."
    enabled = out.strip().lower() == "enabled"

    dcode, dout, _ = _safe_run(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"], 10)
    has_wifi_dev = False
    dev_state = ""
    ssid = ""
    if dcode == 0:
        for line in dout.splitlines():
            parts = _nmcli_split(line)
            if len(parts) < 4:
                continue
            _, dtype, state, conn = parts[0], parts[1], parts[2], parts[3]
            if dtype != "wifi":
                continue
            has_wifi_dev = True
            dev_state = state
            if state == "connected" and conn:
                ssid = conn
                break
    if not has_wifi_dev and enabled:
        return enabled, "missing", "", ""
    return enabled, dev_state, ssid, ""


def wifi(args):
    miss = _missing("nmcli", "control Wi-Fi", "NetworkManager")
    if miss:
        return miss

    on = _parse_bool(args.get("on"))
    changed = False

    if on is not None:
        wanted = "on" if on else "off"
        code, out, err = _safe_run(["nmcli", "radio", "wifi", wanted], 15)
        if code != 0:
            return f"Could not turn Wi-Fi {wanted}: {(err or out).strip() or 'nmcli failed'}."
        changed = True
        time.sleep(0.4)

    enabled, dev_state, ssid, err = _wifi_state()
    if err:
        return err

    verb = "is now" if changed else "is"
    if not enabled:
        return f"Wi-Fi {verb} off."
    if dev_state == "missing":
        return f"Wi-Fi radio {verb} on, but no Wi-Fi adapter was found."
    if ssid:
        return f'Wi-Fi {verb} on, connected to "{ssid}".'
    if "connecting" in dev_state:
        return f"Wi-Fi {verb} on (connecting...)."
    return f"Wi-Fi {verb} on (not connected to a network)."


# --- media (playerctl) ------------------------------------------------------

def _media_status():
    code, out, err = _safe_run(
        ["playerctl", "metadata", "--format", "{{playerName}}\t{{status}}\t{{artist}}\t{{title}}\t{{album}}"],
        10,
    )
    combined = (err or out).strip()
    if code != 0:
        if "no players found" in combined.lower() or "no player" in combined.lower():
            return None, "No media player is running."
        scode, sout, serr = _safe_run(["playerctl", "status"], 10)
        if scode != 0:
            msg = (serr or sout).strip()
            if "no players found" in msg.lower() or "no player" in msg.lower():
                return None, "No media player is running."
            return None, f"Could not check media playback: {msg or 'playerctl failed'}."
        return {"player": "", "status": sout.strip(), "artist": "", "title": "", "album": ""}, ""

    line = out.splitlines()[0] if out.strip() else ""
    parts = (line.split("\t") + ["", "", "", "", ""])[:5]
    return {
        "player": parts[0].strip(),
        "status": parts[1].strip(),
        "artist": parts[2].strip(),
        "title": parts[3].strip(),
        "album": parts[4].strip(),
    }, ""


def media(args):
    miss = _missing("playerctl", "control media playback")
    if miss:
        return miss

    raw_action = str(args.get("action") or "status").strip().lower()
    action = _MEDIA_ALIASES.get(raw_action)
    if not action:
        raise ValueError("action must be one of: play, pause, toggle, next, previous, status")

    cmd_map = {
        "play": "play",
        "pause": "pause",
        "toggle": "play-pause",
        "next": "next",
        "previous": "previous",
    }
    changed = False
    if action != "status":
        code, out, err = _safe_run(["playerctl", cmd_map[action]], 10)
        combined = (err or out).strip()
        if code != 0:
            if "no players found" in combined.lower() or "no player" in combined.lower():
                return "No media player is running."
            return f"Could not run media {action}: {combined or 'playerctl failed'}."
        changed = True
        time.sleep(0.15)

    info, err = _media_status()
    if err:
        return err

    status = info["status"] or "Unknown"
    track_parts = [p for p in (info["artist"], info["title"]) if p]
    track = " — ".join(track_parts)
    player = f" ({info['player']})" if info["player"] else ""
    verb = "is now" if changed else "is"
    if track:
        return f"Media {verb} {status}: {track}{player}."
    return f"Media {verb} {status}{player}."


# --- night light (Sunbird IPC) ----------------------------------------------

def night_light(args):
    miss = _missing("qs", "control night light", "Quickshell")
    if miss:
        return miss

    on = _parse_bool(args.get("on"))
    temp_raw = _parse_number(args.get("temperature"), "temperature")
    changed = False
    clamped = False

    if temp_raw is not None:
        temp = int(round(max(1500.0, min(6500.0, temp_raw))))
        clamped = temp != int(round(temp_raw))
        try:
            _set_sunbird_config("display.nightTemp", temp)
        except Exception as e:
            return f"Could not set night light temperature via Sunbird: {e}."
        changed = True

    if on is not None:
        try:
            _set_sunbird_config("display.nightLight", on)
        except Exception as e:
            return f"Could not toggle night light via Sunbird: {e}."
        changed = True

    if changed:
        time.sleep(0.1)

    try:
        st = json.loads(_ipc("nightlight", "status"))
    except Exception as e:
        return f"Could not read night light state from Sunbird: {e}."

    enabled = bool(st.get("enabled"))
    active = bool(st.get("active"))
    installed = bool(st.get("installed", True))
    cur_temp = st.get("temp")
    schedule = st.get("schedule", "")
    in_schedule = bool(st.get("inSchedule", True))

    verb = "is now" if changed else "is"
    clamp_note = " (clamped to 1500–6500K)" if clamped else ""

    if not enabled:
        return f"Night light {verb} off (warmth set to {cur_temp}K{clamp_note})."
    if not installed:
        return (
            f"Night light {verb} enabled at {cur_temp}K{clamp_note}, "
            "but 'hyprsunset' is not installed so it cannot activate."
        )
    if not in_schedule and not active:
        return (
            f"Night light {verb} enabled at {cur_temp}K{clamp_note}, "
            f"but it is outside its schedule ({schedule}) so it is not active right now."
        )
    return f"Night light {verb} on at {cur_temp}K{clamp_note}."


# --- Do Not Disturb (Sunbird IPC) -------------------------------------------

def do_not_disturb(args):
    miss = _missing("qs", "control Do Not Disturb", "Quickshell")
    if miss:
        return miss

    on = _parse_bool(args.get("on"))
    changed = False
    if on is not None:
        try:
            _set_sunbird_config("notifications.doNotDisturb", on)
        except Exception as e:
            return f"Could not change Do Not Disturb via Sunbird: {e}."
        changed = True

    try:
        st = json.loads(_ipc("sunbird", "status"))
        dnd = bool((st.get("notifications") or {}).get("doNotDisturb"))
    except Exception as e:
        if changed:
            return f"Do Not Disturb is now {'on' if on else 'off'}."
        return f"Could not read Do Not Disturb state from Sunbird: {e}."

    verb = "is now" if changed else "is"
    if dnd:
        return f"Do Not Disturb {verb} on (notification popups are silenced)."
    return f"Do Not Disturb {verb} off."


# --- power profile (powerprofilesctl) ---------------------------------------

def _available_power_profiles():
    code, out, _ = _safe_run(["powerprofilesctl", "list"], 10)
    if code != 0:
        return []
    profiles = []
    for line in out.splitlines():
        m = re.match(r"^\s*\*?\s*(power-saver|balanced|performance)\s*:", line)
        if m:
            profiles.append(m.group(1))
    return profiles


def power_profile(args):
    miss = _missing("powerprofilesctl", "control power profile", "power-profiles-daemon")
    if miss:
        return miss

    raw = args.get("profile")
    changed = False
    if raw is not None and str(raw).strip() != "":
        key = str(raw).strip().lower()
        target = _POWER_ALIASES.get(key)
        if not target:
            raise ValueError("profile must be one of: power-saver, balanced, performance")
        code, out, err = _safe_run(["powerprofilesctl", "set", target], 10)
        if code != 0:
            avail = _available_power_profiles()
            extra = f" Available profiles: {', '.join(avail)}." if avail else ""
            return f"Could not set power profile to {target}: {(err or out).strip() or 'powerprofilesctl failed'}.{extra}"
        changed = True

    code, out, err = _safe_run(["powerprofilesctl", "get"], 10)
    if code != 0:
        return f"Could not read power profile: {(err or out).strip() or 'powerprofilesctl failed'}."

    current = out.strip()
    if changed:
        return f"Power profile is now {current}."
    avail = _available_power_profiles()
    extra = f" (available: {', '.join(avail)})" if avail else ""
    return f"Power profile is {current}{extra}."


# --- screen off (Hyprland DPMS) ---------------------------------------------

def screen_off(args):
    miss = _missing("hyprctl", "turn the screen off", "Hyprland")
    if miss:
        return miss

    code, out, err = _safe_run(DPMS_OFF_CMD, 10)
    if code != 0:
        return f"Could not turn the screen off: {(err or out).strip() or 'hyprctl failed'}."
    return "Screen is now off (move the mouse or press a key to wake it)."


# --- UI descriptions --------------------------------------------------------

def _describe_volume(a):
    parts = []
    if a.get("level") is not None and a.get("level") != "":
        parts.append(f"set to {a['level']}%")
    elif a.get("change") is not None and a.get("change") != "":
        parts.append(f"change by {a['change']}")
    if a.get("mute") is not None and a.get("mute") != "":
        try:
            m = _parse_bool(a.get("mute"), allow_toggle=True)
            parts.append("toggle mute" if m == "toggle" else ("mute" if m else "unmute"))
        except ValueError:
            parts.append(f"mute={a.get('mute')}")
    return ", ".join(parts) or "check volume"


def _describe_mic(a):
    if a.get("mute") is None or a.get("mute") == "":
        return "check microphone"
    try:
        m = _parse_bool(a.get("mute"), allow_toggle=True)
        return "toggle mute" if m == "toggle" else ("mute" if m else "unmute")
    except ValueError:
        return f"mute={a.get('mute')}"


def _describe_brightness(a):
    if a.get("level") is not None and a.get("level") != "":
        return f"set to {a['level']}%"
    if a.get("change") is not None and a.get("change") != "":
        return f"change by {a['change']}"
    return "check brightness"


def _describe_toggle(a):
    if a.get("on") is None or a.get("on") == "":
        return "check status"
    try:
        return "turn on" if _parse_bool(a.get("on")) else "turn off"
    except ValueError:
        return str(a.get("on"))


def _describe_night_light(a):
    parts = []
    if a.get("on") is not None and a.get("on") != "":
        try:
            parts.append("turn on" if _parse_bool(a.get("on")) else "turn off")
        except ValueError:
            parts.append(str(a.get("on")))
    if a.get("temperature") is not None and a.get("temperature") != "":
        parts.append(f"{a['temperature']}K")
    return ", ".join(parts) or "check status"


def _describe_power(a):
    p = str(a.get("profile") or "").strip()
    return f"set to {p}" if p else "check current profile"


# --- tool registry ----------------------------------------------------------

TOOLS = {
    "volume": {
        "fn": volume,
        "policy": "auto",
        "title": "Audio volume",
        "description": (
            "Get or change the speaker/headphone output volume (0-100%, or relative +/- step) "
            "or mute/unmute sound. Call with no arguments to check the current volume."
        ),
        "params": {
            "level": {"type": "number", "description": "target volume percentage (0-100)"},
            "change": {"type": "number", "description": "relative percentage change, e.g. -10 to lower or 10 to raise"},
            "mute": {"type": "boolean", "description": "true to mute, false to unmute"},
        },
        "describe": _describe_volume,
    },
    "mic": {
        "fn": mic,
        "policy": "auto",
        "title": "Microphone",
        "description": "Mute or unmute the microphone, or check whether it is currently muted.",
        "params": {
            "mute": {"type": "boolean", "description": "true to mute, false to unmute; omit to check state"},
        },
        "describe": _describe_mic,
    },
    "brightness": {
        "fn": brightness,
        "policy": "auto",
        "title": "Screen brightness",
        "description": (
            "Get or set laptop screen brightness (1-100%, or relative +/- step). "
            "Call with no arguments to check current brightness."
        ),
        "params": {
            "level": {"type": "number", "description": "target brightness percentage (1-100)"},
            "change": {"type": "number", "description": "relative percentage change, e.g. -10 to dim or 10 to brighten"},
        },
        "describe": _describe_brightness,
    },
    "bluetooth": {
        "fn": bluetooth,
        "policy": _radio_policy,
        "title": "Bluetooth",
        "description": (
            "Turn Bluetooth on or off, or check whether it is on and list connected devices. "
            "Does not pair or connect to new devices."
        ),
        "params": {
            "on": {"type": "boolean", "description": "true to turn on, false to turn off; omit to check status"},
        },
        "describe": _describe_toggle,
    },
    "wifi": {
        "fn": wifi,
        "policy": _radio_policy,
        "title": "Wi-Fi",
        "description": (
            "Turn Wi-Fi on or off, or check whether it is on and which network is connected. "
            "Does not connect to new networks."
        ),
        "params": {
            "on": {"type": "boolean", "description": "true to turn on, false to turn off; omit to check status"},
        },
        "describe": _describe_toggle,
    },
    "media": {
        "fn": media,
        "policy": "auto",
        "title": "Media playback",
        "description": "Control media playback (play, pause, toggle, next, previous) or check what is currently playing.",
        "params": {
            "action": {
                "type": "string",
                "enum": ["play", "pause", "toggle", "next", "previous", "status"],
                "description": "playback action, or 'status' to see what is playing",
            },
        },
        "required": ["action"],
        "detail": "action",
    },
    "night_light": {
        "fn": night_light,
        "policy": "auto",
        "title": "Night light",
        "description": (
            "Turn Sunbird's warm night light (blue-light filter) on or off, set its colour "
            "temperature in kelvin (1500-6500, lower is warmer), or check its current state."
        ),
        "params": {
            "on": {"type": "boolean", "description": "true to enable night light, false to disable"},
            "temperature": {"type": "number", "description": "colour temperature in kelvin (1500-6500, lower is warmer)"},
        },
        "describe": _describe_night_light,
    },
    "do_not_disturb": {
        "fn": do_not_disturb,
        "policy": "auto",
        "title": "Do Not Disturb",
        "description": "Turn Sunbird's Do Not Disturb mode on or off (silences notification popups), or check its state.",
        "params": {
            "on": {"type": "boolean", "description": "true to enable Do Not Disturb, false to disable; omit to check"},
        },
        "describe": _describe_toggle,
    },
    "power_profile": {
        "fn": power_profile,
        "policy": "auto",
        "title": "Power profile",
        "description": "Get or set the power mode: power-saver, balanced, or performance.",
        "params": {
            "profile": {
                "type": "string",
                "enum": ["power-saver", "balanced", "performance"],
                "description": "target power profile; omit to check the current one",
            },
        },
        "describe": _describe_power,
    },
    "screen_off": {
        "fn": screen_off,
        "policy": "ask",
        "title": "Turn screen off",
        "description": "Turn the display(s) off immediately via Hyprland DPMS. Moving the mouse or pressing a key wakes them.",
        "params": {},
        "describe": lambda a: "turn off all displays (DPMS)",
    },
}
