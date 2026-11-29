#!/usr/bin/env bash
# Зупиняємося при помилці, невизначеній змінній або помилці в конвеєрі команд.
set -Eeuo pipefail

# Визначаємо корінь проєкту незалежно від каталогу запуску.
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
readonly ROOT
export VERSION="2.3.0"

# Підключаємо модулі, що містять перевірки, генерацію та запуск компонентів.
for module in common args project docker security traefik proxy wordpress system summary; do
    # shellcheck source=lib/common.sh
    source "$ROOT/lib/${module}.sh"
done

# Встановлюємо змінні CLI до читання конфігураційних рівнів.
init_options
parse_args "$@"

# Завантажуємо defaults → профіль режиму → конкретний сайт → CLI-перевизначення.
load_configuration

# Перевіряємо налаштування, обираємо шлях і зберігаємо попередню ідентичність сайта.
prepare_installation

# Записуємо конфігурацію і шаблони відповідного типу розгортання.
if [[ "$INIT_PROXY" == true ]]; then
    write_proxy_installation
else
    write_site_files
fi

# Перевіряємо згенерований Compose, якщо Docker Compose доступний.
validate_compose

# --no-start не запускає контейнери чи системні інтеграції хоста.
if [[ "$NO_START" == true ]]; then
    if [[ "$INIT_PROXY" != true && ( "$ENABLE_CRON" == true || "$ENABLE_FAIL2BAN" == true ) ]]; then
        log ПОПЕРЕДЖЕННЯ "--no-start не змінює cron або Fail2ban хоста; налаштуйте їх окремо після перевірки"
    fi
    show_summary
    exit 0
fi

# Запускаємо тільки явно обраний компонент після успішної перевірки конфігурації.
if [[ "$INIT_PROXY" == true ]]; then
    start_proxy
else
    start_site
    apply_host_integrations
fi
show_summary
