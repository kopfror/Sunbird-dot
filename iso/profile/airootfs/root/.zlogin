# fix for screen readers
if grep -Fqa 'accessibility=' /proc/cmdline &> /dev/null; then
    setopt SINGLE_LINE_ZLE
fi

~/.automated_script.sh

# Sunbird: open the installer by itself on the first screen (tty1).
# Other screens (Ctrl+Alt+F2...) stay a plain root shell for recovery.
if [[ "$(tty)" == /dev/tty1 && -z "$SUNBIRD_INSTALLER_SHOWN" ]]; then
    export SUNBIRD_INSTALLER_SHOWN=1
    /usr/local/bin/sunbird-installer-session
fi
