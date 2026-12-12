#!/usr/bin/env python3
"""Єдина перевірка параметрів профілю routers/<name>/config.rsc.

Скрипт читає лише прості :global NAME VALUE (рядки з масивами підтримуються)
і не виконує RouterOS-код. Секрети (паролі, ключі) тут не перевіряються:
їхню наявність і плейсхолдери контролює setup.sh, бо це залежить від
режиму --dry-run.

Використання:
    python3 tools/validate-router.py routers/<name>/config.rsc [--quiet]

Код виходу 1, якщо знайдено хоча б одну помилку.
"""
from __future__ import annotations

import ipaddress
import re
import sys
from pathlib import Path

GLOBAL_RE = re.compile(r"^\s*:global\s+([A-Za-z][A-Za-z0-9]*)\s+(.+?)\s*$")
INTERFACE_RE = re.compile(r"^[A-Za-z][A-Za-z0-9._-]*$")
HOST_RE = re.compile(r"^[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?$")
ROS_VERSION_RE = re.compile(r"^[0-9]+\.[0-9]+$")
CONFIG_FILE_RE = re.compile(r"^[A-Za-z0-9._-]+$")
PLACEHOLDER_RE = re.compile(r"^(ЗАМІНІТЬ|CHANGE_ME|REPLACE_ME)")
RATE_RE = re.compile(r"^[1-9][0-9]*[kMG]?$")

BOOL_KEYS = (
    "enableGuest", "enableIot", "enableWifi2Ghz", "enableWifi5Ghz",
    "enableBruteforce", "enableIPv6", "enableMdns", "enableWanSsh",
    "enableWanWinbox", "enableWgSsh", "enableWgWinbox", "enableGuestLimit",
)


def parse_globals(path: Path) -> tuple[dict[str, object], list[str]]:
    """Повертає значення :global та список повторно оголошених імен."""
    values: dict[str, object] = {}
    duplicates: list[str] = []
    for line in path.read_text(encoding="utf-8").splitlines():
        match = GLOBAL_RE.match(line)
        if not match:
            continue
        name, raw = match.group(1), match.group(2).rstrip("\r")
        if name in values:
            duplicates.append(name)
        if raw.startswith("{") and raw.endswith("}"):
            inner = raw[1:-1]
            values[name] = [
                item.strip().strip('"')
                for item in inner.split(";")
                if item.strip()
            ]
        elif len(raw) >= 2 and raw[0] == '"' and raw[-1] == '"':
            values[name] = raw[1:-1]
        else:
            values[name] = raw
    return values, duplicates


def main() -> int:
    args = sys.argv[1:]
    if not args or any(arg in ("-h", "--help") for arg in args):
        print(__doc__.strip(), file=sys.stderr)
        return 2
    quiet = "--quiet" in args
    positional = [arg for arg in args if arg != "--quiet"]
    if len(positional) != 1:
        print("ERROR: очікується рівно один шлях до config.rsc", file=sys.stderr)
        return 2
    path = Path(positional[0])
    if not path.is_file():
        print(f"ERROR: файл не знайдено: {path}", file=sys.stderr)
        return 1

    values, duplicates = parse_globals(path)
    errors: list[str] = []

    def add(message: str) -> None:
        errors.append(message)

    def get(key: str, default: object = "") -> object:
        return values.get(key, default)

    def text(key: str, default: str = "") -> str:
        value = values.get(key, default)
        return value if isinstance(value, str) else ""

    def is_true(key: str) -> bool:
        return text(key) == "true"

    def port(key: str, default: int) -> int | None:
        raw = text(key, str(default))
        if not raw.isdigit() or not 1 <= int(raw) <= 65535:
            add(f"{key} має бути числом 1..65535 (зараз: {raw!r})")
            return None
        return int(raw)

    def interface(key: str, required: bool = False) -> str:
        raw = text(key)
        if not raw:
            if required:
                add(f"{key} не задано")
            return ""
        if not INTERFACE_RE.match(raw):
            add(f"{key}: некоректне ім'я інтерфейсу {raw!r}")
        return raw

    def network(key: str, kind: str) -> None:
        raw = text(key)
        if not raw:
            return
        try:
            if kind == "net":
                ipaddress.ip_network(raw, strict=False)
            elif kind == "iface":
                ipaddress.ip_interface(raw)
            else:
                ipaddress.ip_address(raw)
        except ValueError:
            add(f"{key}: некоректна IP-адреса/мережа {raw!r}")

    for name in duplicates:
        add(f":global {name} оголошено повторно")

    for key in ("routerHost", "routerUser", "adminUser"):
        if not text(key):
            add(f"{key} не задано")
    if text("routerHost") and not HOST_RE.match(text("routerHost")):
        add(f"routerHost: некоректне ім'я хоста {text('routerHost')!r}")

    ssh_port = port("routerSshPort", 22)
    winbox_port = port("routerWinboxPort", 8291)
    if ssh_port is not None and ssh_port == winbox_port:
        add("routerWinboxPort не може збігатися з routerSshPort")

    config_file = text("configFile", "config.rsc")
    if not CONFIG_FILE_RE.match(config_file) or config_file in (".", ".."):
        add(f"configFile: некоректне ім'я {config_file!r}")

    ros_version = text("rosVersion", "7.20")
    if not ROS_VERSION_RE.match(ros_version):
        add(f"rosVersion: очікується major.minor, наприклад 7.20 (зараз: {ros_version!r})")

    for key in BOOL_KEYS:
        value = text(key)
        if value and value not in ("true", "false"):
            add(f"{key}: очікується true або false (зараз: {value!r})")

    # QoS Guest: перевіряємо швидкості лише коли ліміт активний.
    # enableGuestLimit=true при enableGuest=false не є помилкою — ліміт
    # просто не застосовується, бо гостьової мережі немає.
    if is_true("enableGuestLimit"):
        for key in ("guestLimitUpload", "guestLimitDownload"):
            raw = text(key)
            if not RATE_RE.fullmatch(raw):
                add(
                    f"{key}: очікується швидкість RouterOS, наприклад 512k, "
                    f"10M або 1G (зараз: {raw!r})"
                )

    wan = interface("wanInterface")
    bridge = interface("bridgeName")
    trunk = interface("trunkPort")
    lan_ports = get("lanPorts", [])
    if not isinstance(lan_ports, list):
        lan_ports = []
    for item in lan_ports:
        if not INTERFACE_RE.match(item):
            add(f"lanPorts: некоректне ім'я інтерфейсу {item!r}")
    if trunk:
        if wan and trunk == wan:
            add("trunkPort не може збігатися з wanInterface")
        if trunk in lan_ports:
            add("trunkPort не може входити до lanPorts")

    for key in ("wifi2GhzInterface", "wifi5GhzInterface", "vifLan", "vifGuest", "vifIot"):
        interface(key)

    wifi_enabled = is_true("enableWifi2Ghz") or is_true("enableWifi5Ghz")
    if wifi_enabled:
        driver = text("wifiDriver")
        if driver not in ("legacy", "wifi-qcom-ac", "wifi-qcom"):
            add("wifiDriver має бути legacy, wifi-qcom-ac або wifi-qcom (коли Wi-Fi увімкнений)")
        if driver in ("wifi-qcom-ac", "wifi-qcom"):
            if is_true("enableWifi2Ghz") and not text("wifi2GhzInterface"):
                add("Для драйвера wifi-qcom* задайте wifi2GhzInterface")
            if is_true("enableWifi5Ghz") and not text("wifi5GhzInterface"):
                add("Для драйвера wifi-qcom* задайте wifi5GhzInterface")

    vlan_ids: dict[str, int] = {}
    for key in ("vlanLan", "vlanGuest", "vlanIot"):
        raw = text(key)
        if raw:
            if not raw.isdigit() or not 1 <= int(raw) <= 4094:
                add(f"{key} має бути числом 1..4094 (зараз: {raw!r})")
            else:
                vlan_ids[key] = int(raw)
    if len(set(vlan_ids.values())) != len(vlan_ids):
        add("vlanLan/vlanGuest/vlanIot мають бути різними")

    for key in ("netLan", "netGuest", "netIot", "wgNet"):
        network(key, "net")
    for key in ("ipLan", "ipGuest", "ipIot", "wgAddr", "wgPeerAddr"):
        network(key, "iface")
    for key in ("gwLan", "gwGuest", "gwIot"):
        network(key, "addr")

    for key in ("poolLan", "poolGuest", "poolIot"):
        raw = text(key)
        if not raw:
            continue
        if "-" not in raw:
            add(f"{key}: очікується діапазон start-end (зараз: {raw!r})")
            continue
        start, end = (part.strip() for part in raw.split("-", 1))
        try:
            first, last = ipaddress.ip_address(start), ipaddress.ip_address(end)
            if first.version != last.version or int(first) > int(last):
                raise ValueError
        except ValueError:
            add(f"{key}: некоректний діапазон {raw!r}")

    dns = text("dnsUpstream")
    if dns:
        for item in dns.split(","):
            try:
                ipaddress.ip_address(item.strip())
            except ValueError:
                add(f"dnsUpstream: некоректна адреса {item.strip()!r}")

    wg_mode = text("wgEndpointMode", "mikrotik-ddns")
    if wg_mode not in ("ip", "mikrotik-ddns", "disabled"):
        add("wgEndpointMode має бути ip, mikrotik-ddns або disabled")
    if wg_mode == "ip":
        endpoint = text("wgEndpointIp")
        if not endpoint:
            add("Для wgEndpointMode=ip задайте wgEndpointIp")
        elif PLACEHOLDER_RE.match(endpoint):
            add("wgEndpointIp містить плейсхолдер")
        elif not HOST_RE.match(endpoint):
            add(f"wgEndpointIp: некоректне ім'я хоста {endpoint!r}")
    if wg_mode != "disabled":
        port("wgPort", 13231)

    if is_true("enableBruteforce"):
        raw = text("bfPorts")
        if not re.fullmatch(r"[0-9]+(,[0-9]+)*", raw):
            add('bfPorts: очікується список портів через кому, наприклад "22,8291"')
        else:
            for item in raw.split(","):
                if not 1 <= int(item) <= 65535:
                    add(f"bfPorts: порт {item} поза діапазоном 1..65535")

    if is_true("enableWanSsh") or is_true("enableWanWinbox"):
        raw = text("wanAdminAddresses")
        if not raw:
            add("Для WAN SSH/Winbox задайте wanAdminAddresses")
        else:
            for item in raw.split(","):
                try:
                    ipaddress.ip_network(item.strip(), strict=False)
                except ValueError:
                    add(f"wanAdminAddresses: некоректна адреса/мережа {item.strip()!r}")

    if text("TIMEZONE", "x") == "":
        add("TIMEZONE не може бути порожнім")

    if errors:
        for message in errors:
            print(f"ERROR: {message}", file=sys.stderr)
        print(f"FAIL: {len(errors)} помилок у {path}", file=sys.stderr)
        return 1

    if not quiet:
        print(f"PASS: параметри {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
