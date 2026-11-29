#!/usr/bin/env python3
"""802.1X / Enterprise Wi-Fi helper for Sunbird Settings > Network.

Subcommands (python3, nmcli + journalctl only, no sudo):
  add <ssid> <user> <password> [--eap peap|ttls] [--phase2 mschapv2|pap]
      [--anon X] [--domain D] [--profile P] [--autoconnect yes|no] [--up]
      (pass '-' as <password> to read one line from stdin)
  probe <ssid> [--eap peap|ttls] [--phase2 mschapv2|pap] [--user U] [--anon A]
  status <profile>
  fix <profile> <domain>
  list-enterprise
"""
import argparse
import json
import os
import re
import subprocess
import sys
import time
from datetime import datetime, timedelta


def run_nmcli(*args, stdin_text=None, timeout=20):
    return subprocess.run(
        ["nmcli", *args],
        input=stdin_text,
        capture_output=True,
        text=True,
        timeout=timeout,
    )


def profile_exists(name):
    r = run_nmcli("-t", "-f", "NAME", "connection", "show")
    if r.returncode != 0:
        return False
    return name in r.stdout.splitlines()


def set_password_via_edit(profile, password):
    """Set 802-1x.password via nmcli interactive editor on stdin (not argv)."""
    safe_pw = password.replace("\r", "").replace("\n", "")
    script = f"set 802-1x.password {safe_pw}\nsave\nquit\n"
    r = run_nmcli("connection", "edit", profile, stdin_text=script, timeout=15)
    if r.returncode != 0:
        raise RuntimeError((r.stderr or r.stdout or "nmcli edit failed").strip())


def parse_cert_domain_from_journal(since_str):
    """Find the most recent depth=0 peer cert CN in wpa_supplicant logs."""
    r = subprocess.run(
        ["journalctl", "-u", "wpa_supplicant", "--since", since_str, "--no-pager"],
        capture_output=True,
        text=True,
        timeout=10,
    )
    if r.returncode != 0:
        return ""
    pattern = re.compile(
        r"CTRL-EVENT-EAP-PEER-CERT\s+depth=0\b.*?subject='([^']+)'"
    )
    matches = pattern.findall(r.stdout)
    if not matches:
        return ""
    subject = matches[-1]
    cn_match = re.search(r"(?:^|/)CN=([^/]+)", subject)
    if not cn_match:
        return ""
    cn = cn_match.group(1).strip()
    if cn.startswith("*."):
        cn = cn[2:]
    return cn


def cmd_add(args):
    password = args.password
    if password == "-":
        password = sys.stdin.readline().rstrip("\r\n")

    profile = args.profile or args.ssid
    eap = args.eap.lower()
    phase2 = args.phase2.lower()

    common_props = [
        "wifi-sec.key-mgmt", "wpa-eap",
        "802-1x.eap", eap,
        "802-1x.phase2-auth", phase2,
        "802-1x.identity", args.user,
        "802-1x.system-ca-certs", "yes",
        "802-1x.password-flags", "0",
    ]
    if args.anon:
        common_props.extend(["802-1x.anonymous-identity", args.anon])
    if args.domain:
        common_props.extend(["802-1x.domain-suffix-match", args.domain])

    if profile_exists(profile):
        r = run_nmcli(
            "connection", "modify", profile,
            "connection.autoconnect", args.autoconnect,
            *common_props,
        )
    else:
        r = run_nmcli(
            "connection", "add",
            "type", "wifi",
            "con-name", profile,
            "ssid", args.ssid,
            "autoconnect", args.autoconnect,
            *common_props,
        )

    if r.returncode != 0:
        sys.stderr.write((r.stderr or r.stdout or "Failed to save profile").strip() + "\n")
        return 1

    try:
        set_password_via_edit(profile, password)
    except Exception as exc:
        sys.stderr.write(f"Profile saved, but failed to store password: {exc}\n")
        return 1

    if args.up:
        up = run_nmcli("-w", "20", "connection", "up", profile, timeout=25)
        if up.returncode != 0:
            sys.stderr.write((up.stderr or up.stdout or "Connection failed").strip() + "\n")
            return 1

    print(profile)
    return 0


def cmd_probe(args):
    """Try a temporary 802.1X connection once to read the server cert CN."""
    temp_name = f"sunbird-probe-{os.getpid()}"
    since_dt = datetime.now() - timedelta(seconds=2)
    since_str = since_dt.strftime("%Y-%m-%d %H:%M:%S")

    props = [
        "connection", "add",
        "type", "wifi",
        "con-name", temp_name,
        "ssid", args.ssid,
        "autoconnect", "no",
        "wifi-sec.key-mgmt", "wpa-eap",
        "802-1x.eap", args.eap.lower(),
        "802-1x.phase2-auth", args.phase2.lower(),
        "802-1x.identity", args.user or "anonymous",
        "802-1x.system-ca-certs", "yes",
    ]
    if args.anon:
        props.extend(["802-1x.anonymous-identity", args.anon])

    add_r = run_nmcli(*props)
    if add_r.returncode != 0:
        sys.stderr.write((add_r.stderr or add_r.stdout or "Probe setup failed").strip() + "\n")
        return 1

    try:
        # Provide a dummy password via edit so NM starts the EAP handshake
        # without prompting; the server sends its certificate before inner auth.
        try:
            set_password_via_edit(temp_name, "sunbird-probe")
        except Exception:
            pass

        try:
            run_nmcli("-w", "10", "connection", "up", temp_name, timeout=14)
        except subprocess.TimeoutExpired:
            pass

        domain = ""
        for _ in range(6):
            domain = parse_cert_domain_from_journal(since_str)
            if domain:
                break
            time.sleep(0.5)

        if not domain:
            sys.stderr.write("Could not discover server certificate domain from wpa_supplicant logs.\n")
            return 1

        print(domain)
        return 0
    finally:
        run_nmcli("connection", "delete", temp_name)


def get_profile_status(profile):
    r = run_nmcli(
        "-g",
        "802-1x.system-ca-certs,802-1x.ca-cert,802-1x.domain-suffix-match,802-11-wireless-security.key-mgmt,802-11-wireless.ssid",
        "connection",
        "show",
        profile,
    )
    if r.returncode != 0:
        return None
    lines = r.stdout.splitlines()
    while len(lines) < 5:
        lines.append("")
    sys_ca, ca_cert, suffix_match, key_mgmt, ssid = [x.strip() for x in lines[:5]]
    domain = suffix_match
    has_ca = (sys_ca == "yes") or bool(ca_cert)
    verified = bool(has_ca and domain)
    return {
        "verified": verified,
        "domain": domain,
        "keyMgmt": key_mgmt,
        "ssid": ssid,
    }


def cmd_status(args):
    info = get_profile_status(args.profile)
    if info is None:
        sys.stderr.write(f"Profile '{args.profile}' not found\n")
        return 1
    json.dump({"verified": info["verified"], "domain": info["domain"]}, sys.stdout)
    sys.stdout.write("\n")
    return 0


def cmd_fix(args):
    domain = args.domain.strip()
    if not domain:
        sys.stderr.write("Domain must not be empty\n")
        return 1
    r = run_nmcli(
        "connection", "modify", args.profile,
        "802-1x.system-ca-certs", "yes",
        "802-1x.domain-suffix-match", domain,
    )
    if r.returncode != 0:
        sys.stderr.write((r.stderr or r.stdout or "Failed to update profile").strip() + "\n")
        return 1
    print(domain)
    return 0


def cmd_list_enterprise(_args):
    profiles = []
    r = run_nmcli("-t", "-f", "NAME,TYPE", "connection", "show")
    if r.returncode == 0:
        for line in r.stdout.splitlines():
            parts = line.rsplit(":", 1)
            if len(parts) == 2 and parts[1] == "802-11-wireless":
                name = parts[0]
                info = get_profile_status(name)
                if info and "eap" in info["keyMgmt"].lower():
                    profiles.append({
                        "profile": name,
                        "ssid": info["ssid"] or name,
                        "verified": info["verified"],
                        "domain": info["domain"],
                    })

    enterprise_ssids = []
    scan_r = run_nmcli("-t", "-f", "SSID,SECURITY", "device", "wifi", "list")
    if scan_r.returncode == 0:
        seen = set()
        for line in scan_r.stdout.splitlines():
            parts = line.rsplit(":", 1)
            if len(parts) == 2 and "802.1X" in parts[1]:
                ssid = parts[0]
                if ssid and ssid not in seen:
                    seen.add(ssid)
                    enterprise_ssids.append(ssid)

    json.dump({"profiles": profiles, "enterpriseSsids": enterprise_ssids}, sys.stdout)
    sys.stdout.write("\n")
    return 0


def main():
    parser = argparse.ArgumentParser(description="Sunbird 802.1X Wi-Fi helper")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_add = sub.add_parser("add")
    p_add.add_argument("ssid")
    p_add.add_argument("user")
    p_add.add_argument("password")
    p_add.add_argument("--eap", choices=["peap", "ttls"], default="peap")
    p_add.add_argument("--phase2", choices=["mschapv2", "pap"], default="mschapv2")
    p_add.add_argument("--anon", default="")
    p_add.add_argument("--domain", default="")
    p_add.add_argument("--profile", default="")
    p_add.add_argument("--autoconnect", choices=["yes", "no"], default="yes")
    p_add.add_argument("--up", action="store_true")

    p_probe = sub.add_parser("probe")
    p_probe.add_argument("ssid")
    p_probe.add_argument("--eap", choices=["peap", "ttls"], default="peap")
    p_probe.add_argument("--phase2", choices=["mschapv2", "pap"], default="mschapv2")
    p_probe.add_argument("--user", default="")
    p_probe.add_argument("--anon", default="")

    p_status = sub.add_parser("status")
    p_status.add_argument("profile")

    p_fix = sub.add_parser("fix")
    p_fix.add_argument("profile")
    p_fix.add_argument("domain")

    sub.add_parser("list-enterprise")

    args = parser.parse_args()
    handlers = {
        "add": cmd_add,
        "probe": cmd_probe,
        "status": cmd_status,
        "fix": cmd_fix,
        "list-enterprise": cmd_list_enterprise,
    }
    sys.exit(handlers[args.cmd](args))


if __name__ == "__main__":
    main()
