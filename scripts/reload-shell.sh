#!/usr/bin/env bash
# Restart Sunbird (Super+R) and reopen Settings on the same page if it was open.
page="$(qs -c sunbird ipc call settings openedPage 2>/dev/null | tr -d '\r\n')"
pkill -x qs
# Blue Line's helpers the shell started; the wake-word listener doesn't notice its shell is gone and a new one
# would start next to it (two listeners: double or lost calls)
pkill -f 'sunbird/scripts/blueline-(wake|hear|voxtral|overlay)[.]py'
sleep 0.3
setsid qs -c sunbird >/dev/null 2>&1 < /dev/null &
if [[ -n "$page" ]]; then
    for _ in $(seq 1 40); do        # wait up to ~8 s for the new shell
        sleep 0.2
        qs -c sunbird ipc call settings openPage "$page" >/dev/null 2>&1 && break
    done
fi
