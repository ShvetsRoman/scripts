#!/usr/bin/env bash
# Локальні перевірки менеджера без підключення до реального роутера.
# Мережеві операції імітуються підставними ssh/scp у тимчасовому PATH.
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT

PASS=0
pass(){ printf 'PASS: %s\n' "$*"; PASS=$((PASS + 1)); }
fail(){ printf 'FAIL: %s\n' "$*" >&2; exit 1; }

mkdir -p "$TMP/bin" "$TMP/routers"
cp -r "$ROOT/setup.sh" "$ROOT/tools" "$ROOT/templates" "$TMP/"
cp -r "$ROOT/routers/hap-ac" "$ROOT/routers/vbox-test" "$TMP/routers/"

reset_profiles(){
    rm -rf "$TMP/routers"
    mkdir -p "$TMP/routers"
    cp -r "$ROOT/routers/hap-ac" "$ROOT/routers/vbox-test" "$TMP/routers/"
}

fill_hap_secrets(){
    sed -i \
      -e 's/ЗАМІНІТЬ_ПАРОЛЬ_АДМІНА/TestAdminPass-2026!/' \
      -e 's/ЗАМІНІТЬ_ПАРОЛЬ_WIFI/TestWifiPass-2026!/' \
      -e 's/ЗАМІНІТЬ_ПАРОЛЬ_ГОСТЯ/TestGuestPass-2026!/' \
      -e 's/ЗАМІНІТЬ_ПАРОЛЬ_IOT/TestIotPass-2026!/' \
      -e 's/ЗАМІНІТЬ_КЛЮЧ_WG/AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=/' \
      "$TMP/routers/hap-ac/config.rsc"
}

# Підставні ssh/scp: пишуть виклики в журнал і не торкаються мережі.
cat >"$TMP/bin/ssh" <<'EOF'
#!/usr/bin/env bash
printf 'ssh %s\n' "$*" >>"${FAKE_LOG:?}"
[[ "${FAKE_SSH_FAIL:-0}" == 1 ]] && exit 255
exit 0
EOF
cat >"$TMP/bin/scp" <<'EOF'
#!/usr/bin/env bash
printf 'scp %s\n' "$*" >>"${FAKE_LOG:?}"
exit 0
EOF
chmod 755 "$TMP/bin/ssh" "$TMP/bin/scp"
touch "$TMP/key"

run_mock(){
    FAKE_LOG="$TMP/transport.log" PATH="$TMP/bin:$PATH" "$TMP/setup.sh" "$@"
}

# --- Базові перевірки ---
bash -n "$TMP/setup.sh" || fail "bash -n"
pass "bash -n"

python3 "$ROOT/tests/test-rsc-static.py" >/dev/null || fail "статичні перевірки RSC"
pass "статичні перевірки RSC"

LIST_OUT="$("$TMP/setup.sh" --list)"
grep -q 'hap-ac' <<<"$LIST_OUT" || fail "--list не показує hap-ac"
grep -q 'vbox-test' <<<"$LIST_OUT" || fail "--list не показує vbox-test"
pass "--list показує профілі"

# --- Створення нового профілю з шаблону ---
"$TMP/setup.sh" --new demo-router >/dev/null
[[ -f "$TMP/routers/demo-router/config.rsc" ]] || fail "--new: немає config.rsc"
[[ -f "$TMP/routers/demo-router/expect.conf" ]] || fail "--new: немає expect.conf"
grep -qx 'description=Профіль demo-router — заповніть опис' "$TMP/routers/demo-router/meta" \
    || fail "--new: не оновлено meta"
"$TMP/setup.sh" --name demo-router --dry-run >/dev/null 2>&1 \
    || fail "--new: створений профіль не проходить dry-run"

if "$TMP/setup.sh" --new demo-router >/dev/null 2>&1; then
    fail "--new перезаписує існуючий профіль"
fi
if "$TMP/setup.sh" --new '../bad' >/dev/null 2>&1; then
    fail "--new приймає шлях"
fi
if "$TMP/setup.sh" --new 'Bad_Name' >/dev/null 2>&1; then
    fail "--new приймає некоректне ім'я"
fi
if "$TMP/setup.sh" --new demo2 --name hap-ac >/dev/null 2>&1; then
    fail "--new поєднується з --name"
fi
[[ ! -e "$TMP/routers/demo2" ]] || fail "--new створив профіль попри конфлікт опцій"
rm -rf "$TMP/routers/demo-router"
pass "--new створює профіль зі шаблону"

if "$TMP/setup.sh" --name '../hap-ac' --dry-run >/dev/null 2>&1; then
    fail "некоректна --name прийнята"
fi
if "$TMP/setup.sh" --name no-such-router --dry-run >/dev/null 2>&1; then
    fail "неіснуючий профіль прийнятий"
fi
pass "некоректні --name відхиляються"

DRY_OUTPUT="$("$TMP/setup.sh" --name hap-ac --dry-run 2>&1)"
grep -q 'Trunk: ether5' <<<"$DRY_OUTPUT" || fail "немає рядка про trunk"
grep -q 'mDNS: true' <<<"$DRY_OUTPUT" || fail "немає рядка про mDNS"
grep -q 'Завантаження без --reset не застосовує' <<<"$DRY_OUTPUT" || fail "немає попередження про --reset"
"$TMP/setup.sh" --name vbox-test --dry-run >/dev/null 2>&1 || fail "dry-run vbox-test"
pass "dry-run обох профілів"

# Шаблон нового роутера проходить ту саму локальну перевірку.
cp -r "$ROOT/templates/router" "$TMP/routers/template-check"
"$TMP/setup.sh" --name template-check --dry-run >/dev/null 2>&1 || fail "dry-run шаблону"
pass "dry-run шаблону нового роутера"

# --- --check: локальна перевірка всіх профілів ---
CHECK_OUT="$("$TMP/setup.sh" --check 2>&1)" || fail "--check завершився з помилкою"
grep -q 'Усі профілі routers/ пройшли перевірку' <<<"$CHECK_OUT" || fail "--check: очікуваний успіх відсутній"
pass "--check перевіряє всі профілі локально"

CHECK_ONE_OUT="$("$TMP/setup.sh" --check --name hap-ac 2>&1)" || fail "--check --name hap-ac завершився з помилкою"
grep -q "Профіль 'hap-ac' пройшло перевірку" <<<"$CHECK_ONE_OUT" || fail "--check --name hap-ac: очікуваний успіх відсутній"
pass "--check --name hap-ac проходить перевірку"

if "$TMP/setup.sh" --check --name no-such-router >/dev/null 2>&1; then
    fail "--check --name приймає неіснуючий профіль"
fi
pass "--check --name відхиляє неіснуючий профіль"

mkdir -p "$TMP/outside"
cp "$TMP/routers/hap-ac/config.rsc" "$TMP/outside/config.rsc"
if "$TMP/setup.sh" --check --name ../outside >/dev/null 2>&1; then
    fail "--check --name приймає шлях поза routers/"
fi
rm -rf "$TMP/outside"
pass "--check --name відхиляє шлях поза routers/"

"$TMP/setup.sh" --new bad-router >/dev/null 2>&1
sed -i 's/:global routerSshPort 22/:global routerSshPort 70000/' "$TMP/routers/bad-router/config.rsc"
if "$TMP/setup.sh" --check >/dev/null 2>&1; then
    fail "--check не виявив невірний порт"
fi
rm -rf "$TMP/routers/bad-router"
pass "--check виявляє невірні параметри"

# --- Валідація параметрів ---
sed -i 's/:global routerSshPort 22/:global routerSshPort 70000/' "$TMP/routers/hap-ac/config.rsc"
if "$TMP/setup.sh" --name hap-ac --dry-run >/dev/null 2>&1; then
    fail "некоректний SSH-порт прийнятий"
fi
reset_profiles
sed -i -E 's/:global rosVersion "[0-9]+\.[0-9]+"/:global rosVersion "7"/' "$TMP/routers/hap-ac/config.rsc"
if "$TMP/setup.sh" --name hap-ac --dry-run >/dev/null 2>&1; then
    fail "некоректний rosVersion прийнятий"
fi
reset_profiles
sed -i 's/:global wifiDriver "legacy"/:global wifiDriver "unknown"/' "$TMP/routers/hap-ac/config.rsc"
if "$TMP/setup.sh" --name hap-ac --dry-run >/dev/null 2>&1; then
    fail "невідомий wifiDriver прийнятий"
fi
reset_profiles
sed -i 's/:global trunkPort "ether5"/:global trunkPort "ether1"/' "$TMP/routers/hap-ac/config.rsc"
if "$TMP/setup.sh" --name hap-ac --dry-run >/dev/null 2>&1; then
    fail "trunkPort = wanInterface прийнятий"
fi
reset_profiles
sed -i 's/:global trunkPort "ether5"/:global trunkPort "ether2"/' "$TMP/routers/hap-ac/config.rsc"
if "$TMP/setup.sh" --name hap-ac --dry-run >/dev/null 2>&1; then
    fail "trunkPort з lanPorts прийнятий"
fi
reset_profiles
sed -i 's|:global netLan "192.168.10.0/24"|:global netLan "192.168.10.0/33"|' "$TMP/routers/hap-ac/config.rsc"
if "$TMP/setup.sh" --name hap-ac --dry-run >/dev/null 2>&1; then
    fail "некоректна мережа прийнята"
fi
reset_profiles
pass "валідатор відхиляє некоректні параметри"

# --- QoS Guest ---
QOS_ON="$("$TMP/setup.sh" --name hap-ac --dry-run 2>&1)"
grep -q 'Guest QoS: 10M/10M' <<<"$QOS_ON" || fail "dry-run: немає Guest QoS"

sed -i 's/:global guestLimitUpload "10M"/:global guestLimitUpload "10MB"/' "$TMP/routers/hap-ac/config.rsc"
if "$TMP/setup.sh" --name hap-ac --dry-run >/dev/null 2>&1; then
    fail "некоректна швидкість Guest upload прийнята"
fi
reset_profiles

sed -i 's/:global guestLimitDownload "10M"/:global guestLimitDownload "10MB"/' "$TMP/routers/hap-ac/config.rsc"
if "$TMP/setup.sh" --name hap-ac --dry-run >/dev/null 2>&1; then
    fail "некоректна швидкість Guest download прийнята"
fi
reset_profiles

sed -i 's/:global enableGuest true/:global enableGuest false/' "$TMP/routers/hap-ac/config.rsc"
QOS_OFF="$("$TMP/setup.sh" --name hap-ac --dry-run 2>&1)" || fail "Guest вимкнено: dry-run зламався"
grep -q 'Guest QoS: не застосовується' <<<"$QOS_OFF" || fail "Guest вимкнено: немає повідомлення"
reset_profiles

sed -i 's/:global enableGuestLimit true/:global enableGuestLimit false/' "$TMP/routers/hap-ac/config.rsc"
QOS_DISABLED="$("$TMP/setup.sh" --name hap-ac --dry-run 2>&1)" || fail "enableGuestLimit=false: dry-run зламався"
grep -q 'Guest QoS: вимкнено' <<<"$QOS_DISABLED" || fail "немає Guest QoS: вимкнено"
reset_profiles
pass "QoS Guest: параметри та dry-run"

# Wi-Fi вимкнено — драйвер не перевіряється, паролі Wi-Fi не обов'язкові.
sed -i \
  -e 's/:global enableWifi2Ghz true/:global enableWifi2Ghz false/' \
  -e 's/:global enableWifi5Ghz true/:global enableWifi5Ghz false/' \
  -e 's/:global wifiDriver "legacy"/:global wifiDriver "ignored-when-disabled"/' \
  "$TMP/routers/hap-ac/config.rsc"
"$TMP/setup.sh" --name hap-ac --dry-run >/dev/null 2>&1 || fail "Wi-Fi вимкнено: зайва перевірка драйвера"
reset_profiles

# Лише 5 ГГц: гостьовий пароль усе одно обов'язковий.
sed -i 's/:global enableWifi2Ghz true/:global enableWifi2Ghz false/' "$TMP/routers/hap-ac/config.rsc"
FIVE_GHZ="$("$TMP/setup.sh" --name hap-ac --dry-run 2>&1)"
grep -q 'guestPassword' <<<"$FIVE_GHZ" || fail "5 ГГц: guestPassword не вимагається"
reset_profiles
pass "залежність Wi-Fi секретів від діапазонів"

# --- Плейсхолдери блокують реальну передачу ---
: >"$TMP/transport.log"
if run_mock --name hap-ac --key "$TMP/key" >/dev/null 2>&1; then
    fail "передача з плейсхолдерами дозволена"
fi
[[ ! -s "$TMP/transport.log" ]] || fail "плейсхолдери: була мережева спроба"
pass "плейсхолдери блокують передачу без мережі"

# --- Імітація успішного завантаження ---
fill_hap_secrets
: >"$TMP/transport.log"
run_mock --name hap-ac --key "$TMP/key" >/dev/null 2>&1 || fail "макет upload завершився помилкою"
grep -q '^ssh .*:put connected' "$TMP/transport.log" || fail "немає SSH-перевірки"
grep -q '^scp ' "$TMP/transport.log" || fail "немає SCP-передачі"
if grep -q 'reset-configuration' "$TMP/transport.log"; then
    fail "reset без --reset"
fi
pass "upload без reset: SSH, потім SCP"

# --- Імітація reset: SCP мусить бути до reset ---
: >"$TMP/transport.log"
run_mock --name hap-ac --key "$TMP/key" --reset --yes >/dev/null 2>&1 || fail "макет reset завершився помилкою"
SCP_LINE="$(grep -n '^scp ' "$TMP/transport.log" | head -n1 | cut -d: -f1)"
RESET_LINE="$(grep -n 'reset-configuration' "$TMP/transport.log" | head -n1 | cut -d: -f1)"
[[ -n "$SCP_LINE" && -n "$RESET_LINE" && "$SCP_LINE" -lt "$RESET_LINE" ]] || fail "reset до SCP"
[[ "$(grep -c 'reset-configuration' "$TMP/transport.log")" -eq 1 ]] || fail "reset надіслано не один раз"
pass "reset: рівно один раз після SCP"

# --- Збій SSH не повинен передавати файл чи робити reset ---
: >"$TMP/transport.log"
if FAKE_SSH_FAIL=1 run_mock --name hap-ac --key "$TMP/key" --reset --yes >/dev/null 2>&1; then
    fail "збій SSH не зупинив сценарій"
fi
if grep -qE '^(scp |ssh .*reset-configuration)' "$TMP/transport.log"; then
    fail "після збою SSH була передача або reset"
fi
pass "збій SSH зупиняє сценарій"

reset_profiles
printf '%s\n' "PASS: local setup.sh tests ($PASS перевірок)"
