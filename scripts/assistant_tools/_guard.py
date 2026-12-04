"""Hard limits under the approval layer.

Some commands are refused before the user is even asked, because one wrong
click (or a model fooled by text in a web page or file) would do damage that
cannot be undone: wiping the home folder or the whole disk, formatting
drives, opening the whole system's permissions, fork bombs, running scripts
straight from the internet, killing the desktop session. No approval can
unlock these. The model is told to explain instead, and the user can still
run anything they really want in a terminal themselves.

blocked(command) -> reason string, or "" when the command may be offered.
"""

import os
import re
import shlex

HOME = os.path.realpath(os.path.expanduser("~"))

# Folders whose removal / recursive change wipes the system or all user data.
_CRITICAL = {"/", "/bin", "/boot", "/dev", "/etc", "/home", "/lib", "/lib64", "/opt",
             "/proc", "/root", "/run", "/sbin", "/srv", "/sys", "/usr", "/var", HOME,
             os.path.dirname(HOME)}

_SEGMENT_SPLIT = re.compile(r"\|\||&&|[;|&\n]")

_PATTERNS = [
    (re.compile(r":\s*\(\s*\)\s*\{[^}]*:\s*\|\s*:"), "a fork bomb (it freezes the computer)"),
    (re.compile(r"\b(curl|wget|fetch)\b[^|;&]*\|\s*(sudo\s+)?(ba|z|da|k|fi)?sh\b"),
     "runs a script straight from the internet"),
    (re.compile(r"\b(curl|wget)\b[^|;&]*\|\s*(sudo\s+)?(python3?|perl|ruby|node)\b"),
     "runs a script straight from the internet"),
    (re.compile(r"\b(ba|z|da)?sh\s+(-c\s+)?[\"']?\$\(\s*(curl|wget)\b"),
     "runs a script straight from the internet"),
    (re.compile(r">\s*/dev/(sd[a-z]|nvme\d|mmcblk\d|vd[a-z]|hd[a-z])"), "writes over a whole disk"),
    (re.compile(r"\bhyprctl\s+dispatch\s+(exit\b|\S*hl\.dsp\.exit\b)|\bloginctl\s+(terminate|kill)-"),
     "ends the desktop session"),
]

_DISK_TOOLS = {"mkfs", "mke2fs", "mkswap", "wipefs", "fdisk", "sfdisk", "cfdisk", "gdisk",
               "sgdisk", "parted", "blkdiscard", "cryptsetup"}
_SESSION_PROCS = {"hyprland", "qs", "quickshell", "systemd", "sddm", "gdm", "greetd",
                  "pipewire", "wireplumber", "dbus-daemon", "dbus-broker"}


def _norm(path):
    """Resolves ~, $HOME, .., trailing /* to a real absolute path."""
    p = path.strip().strip("\"'")
    p = p.replace("${HOME}", "~").replace("$HOME", "~")
    p = re.sub(r"/\*+$", "", p) or "/"
    if p in ("*", ".*"):
        p = "."
    p = os.path.expanduser(p)
    if not os.path.isabs(p):
        p = os.path.join(HOME, p)   # commands run in the home folder
    return os.path.realpath(p)


def _critical(path):
    return _norm(path) in _CRITICAL


def _words(segment):
    try:
        return shlex.split(segment, comments=True)
    except ValueError:
        return segment.split()


def _check_segment(words):
    # skip leading env assignments and wrappers
    while words and (re.fullmatch(r"\w+=.*", words[0]) or words[0] in
                     ("env", "nohup", "nice", "ionice", "time", "command", "builtin", "exec",
                      "setsid", "timeout", "stdbuf", "xargs", "sudo", "doas", "pkexec", "run0")):
        words = words[1:]
        if words and words[0].lstrip("-").isdigit():   # timeout 10 ...
            words = words[1:]
    if not words:
        return ""
    cmd = os.path.basename(words[0])
    args = words[1:]
    flags = "".join(a.lstrip("-") for a in args if a.startswith("-") and not a.startswith("--"))
    long_flags = {a for a in args if a.startswith("--")}
    targets = [a for a in args if not a.startswith("-")]

    if cmd == "rm" and ("r" in flags.lower() or "--recursive" in long_flags):
        bad = [t for t in targets if _critical(t)]
        if bad or "--no-preserve-root" in long_flags:
            return f"deletes a whole system or home folder ({', '.join(bad) or '/'})"
    if cmd in ("chmod", "chown", "chgrp") and ("R" in flags or "--recursive" in long_flags):
        bad = [t for t in targets[1:] if _critical(t)]
        if bad:
            return f"changes permissions of a whole system or home folder ({', '.join(bad)})"
    if cmd == "find" and ("-delete" in args or ("-exec" in args and "rm" in args)):
        roots = [a for a in args[:3] if not a.startswith("-")]
        if any(_critical(r) for r in roots):
            return "deletes files across a whole system or home folder"
    if cmd.split(".")[0] in _DISK_TOOLS:
        return "formats or repartitions a disk"
    if cmd == "dd" and any(a.startswith("of=/dev/") for a in args):
        return "writes over a whole disk"
    if cmd == "shred" and any(t.startswith("/dev/") for t in targets):
        return "erases a whole disk"
    if cmd in ("mv",) and targets and any(_critical(t) for t in targets[:-1]):
        return "moves a whole system or home folder"
    if cmd in ("pkill", "killall") and any(t.lower() in _SESSION_PROCS for t in targets):
        return "kills the desktop session or a core service"
    if cmd == "kill" and any(t in ("-1", "1") for t in args):
        return "kills every process"
    if cmd == "crontab" and "r" in flags:
        return "deletes all scheduled jobs"
    if cmd in ("systemctl",) and args[:1] and args[0] in ("poweroff", "halt", "reboot", "kexec",
                                                         "suspend", "hibernate"):
        return "turns off or restarts the computer"
    if cmd in ("poweroff", "shutdown", "reboot", "halt"):
        return "turns off or restarts the computer"
    return ""


def blocked(command):
    """Reason the command can never be run by the assistant, or ""."""
    text = str(command or "")
    for rx, why in _PATTERNS:
        if rx.search(text):
            return why
    for seg in _SEGMENT_SPLIT.split(text):
        seg = seg.strip().lstrip("({").strip()
        # look inside $( ... ) and `...` too
        inner = re.findall(r"\$\(([^)]*)\)|`([^`]*)`", seg)
        for part in [seg] + [a or b for a, b in inner]:
            why = _check_segment(_words(part))
            if why:
                return why
    return ""


REFUSAL = ("Refused without asking: this action {why}. The assistant never does such "
           "things, even with permission. Do not try another way to do the same thing. "
           "Explain the risk to the user; if they really want it, they can run it in a "
           "terminal themselves.")
