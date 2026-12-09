#!/usr/bin/env bash
# Reload Sunbird (Super+R) in place: the bar is gone for only ~0.1 s (a cover was tried and took longer than
# the reload itself). Settings is its own app (settings.qml) and stays open by itself.
q() { timeout 2 qs -c sunbird ipc call "$@" 2>/dev/null; }

# Sunbird's own panels that are open now, to open them again after the reload (a reload starts them closed)
panels=()
[[ "$(q dashboard isOpen)" == true ]] && panels+=(dashboard)
before="$(q sunbird generation)"
# only a number counts ("Not ready to accept queries yet." comes back while a reload is under way)
[[ "$before" =~ ^[0-9]+$ ]] || before=""

# Wait until the new shell answers: its generation differs from the old one (the old shell answers until
# the reload is done). Up to ~8 s.
wait_new() {
    local end=$((SECONDS + 8)) g
    while (( SECONDS < end )); do
        g="$(q sunbird generation)"
        [[ "$g" =~ ^[0-9]+$ && "$g" != "$before" ]] && return 0
        sleep 0.1
    done
    return 1
}

# Reload in place when the shell answers: the bar and wallpaper stay on screen.
# Only a shell that is gone or stuck is killed and started.
if ! timeout 3 qs -c sunbird ipc call sunbird reload >/dev/null 2>&1; then
    pkill -f '^qs -c sunbird$'
    sleep 0.3
    before=""
    setsid qs -c sunbird >/dev/null 2>&1 < /dev/null &
fi
wait_new
for p in "${panels[@]}"; do q "$p" open >/dev/null; done
exit 0
