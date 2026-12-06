#!/usr/bin/env python3
"""Статичні структурні перевірки RouterOS script (не замінюють імпорт у CHR).

Спільні інваріанти перевіряються для кожного routers/*/config.rsc.
Профільно-специфічні очікування описані поруч у routers/<name>/expect.conf,
тому додавання нового роутера не потребує правок цього файлу.
"""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
profiles = sorted((root / "routers").glob("*/config.rsc"))
if not profiles:
    raise SystemExit("FAIL: не знайдено жодного профілю routers/*/config.rsc")


def strip_code(source: str) -> str:
    # Спочатку видаляємо рядки в лапках, потім коментарі: інакше "#" усередині
    # значення (наприклад, пароля) обріже код і спотворить результат.
    code = re.sub(r'"(?:\\.|[^"\\])*"', '""', source)
    code = "\n".join(line.split("#", 1)[0] for line in code.splitlines())
    return code


# Плейсхолдери, які очікуються в профілях і обробляються check_secret у setup.sh.
ALLOWED_PLACEHOLDERS = {
    "ЗАМІНІТЬ_ПАРОЛЬ_АДМІНА", "ЗАМІНІТЬ_ПАРОЛЬ_WIFI", "ЗАМІНІТЬ_ПАРОЛЬ_ГОСТЯ",
    "ЗАМІНІТЬ_ПАРОЛЬ_IOT", "ЗАМІНІТЬ_КЛЮЧ_WG",
    "ЗАМІНІТЬ_НА_ПАРОЛЬ_SSH", "ЗАМІНІТЬ_НА_ПАРОЛЬ_ADMIN",
}

SECTIONS = {"required", "forbidden", "regex"}


def load_expect(path: Path):
    """Читає expect.conf: точні підрядки та регулярні вирази профілю."""
    required, forbidden, regexes = [], [], []
    section = None
    for number, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        header = re.fullmatch(r"\[(required|forbidden|regex)\]", line)
        if header:
            section = header.group(1)
            continue
        if section not in SECTIONS:
            raise SystemExit(f"FAIL [{path}]: рядок {number} поза секцією: {line}")
        {"required": required, "forbidden": forbidden, "regex": regexes}[section].append(line)
    return required, forbidden, regexes


for path in profiles:
    profile = path.parent.name
    source = path.read_text(encoding="utf-8")
    code = strip_code(source)

    expect_path = path.parent / "expect.conf"
    if not expect_path.is_file():
        raise SystemExit(
            f"FAIL [{profile}]: немає {expect_path.relative_to(root)} "
            "(додайте очікування профілю)"
        )
    required, forbidden, regexes = load_expect(expect_path)

    for opening, closing in (("{", "}"), ("(", ")")):
        depth = 0
        for char in code:
            if char == opening:
                depth += 1
            elif char == closing:
                depth -= 1
            if depth < 0:
                raise SystemExit(f"FAIL [{profile}]: зайва закривальна дужка {closing}")
        if depth:
            raise SystemExit(f"FAIL [{profile}]: незбалансовані дужки {opening}{closing}: {depth}")

    globals_declared = set(re.findall(r"^:global\s+([A-Za-z][A-Za-z0-9]*)", source, re.M))
    globals_declared |= set(re.findall(r"^\s*:local\s+([A-Za-z][A-Za-z0-9]*)", source, re.M))
    variables_used = set(re.findall(r"\$([A-Za-z][A-Za-z0-9]*)", code))
    missing = sorted(variables_used - globals_declared - {"p"})
    if missing:
        raise SystemExit(f"FAIL [{profile}]: невизначені змінні: " + ", ".join(missing))

    placeholders = set(re.findall(r"ЗАМІНІТЬ_[A-ZА-ЯІЇЄ_0-9]+", source))
    unknown = sorted(placeholders - ALLOWED_PLACEHOLDERS)
    if unknown:
        raise SystemExit(
            f"FAIL [{profile}]: незнайомі плейсхолдери (додайте обробку в setup.sh): "
            + ", ".join(unknown)
        )

    # Порти служб задаються змінними, а доступ через WG — тумблерами:
    # жорсткий порт 8291 або безумовний wgNet у available-from — регресія.
    if re.search(r"set winbox port=8291", code):
        raise SystemExit(f"FAIL [{profile}]: жорсткий порт 8291 у /ip service set winbox")
    if "available-from=$netLan,$wgNet" in code:
        raise SystemExit(f"FAIL [{profile}]: безумовний wgNet у available-from")

    # Fail-safe порядок: якщо FIREWALL є, він мусить стояти до WAN-клієнта,
    # інакше збій у пізнішому розділі лишає роутер відкритим.
    fw = re.search(r"^#.*FIREWALL", source, re.M)
    wan = source.find("/ip dhcp-client")
    if fw is not None and wan != -1 and wan < fw.start():
        raise SystemExit(f"FAIL [{profile}]: WAN DHCP стоїть до FIREWALL")

    for fragment in required:
        if fragment not in source:
            raise SystemExit(f"FAIL [{profile}]: відсутній обов'язковий фрагмент: {fragment}")
    for fragment in forbidden:
        if fragment in source:
            raise SystemExit(f"FAIL [{profile}]: залишився заборонений фрагмент: {fragment}")
    for pattern in regexes:
        if not re.search(pattern, source, re.S):
            raise SystemExit(f"FAIL [{profile}]: немає збігу regex: {pattern}")

print(f"PASS: структура RSC, змінні, плейсхолдери для {len(profiles)} профілів")
