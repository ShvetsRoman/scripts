#!/usr/bin/env bash
# Перевіряємо діапазони адрес і згенеровану конфігурацію Docker Compose.

# --- Перевірка мереж ---

# Повертає 0, якщо рядок є коректним IPv4/CIDR, інакше 1.
# Наприклад: 172.30.0.0/24 — коректно, 300.1.0.0/24 — ні.
valid_cidr() {
    local cidr="$1" address prefix octet
    [[ "$cidr" == */* ]] || return 1
    address="${cidr%/*}" prefix="${cidr#*/}"
    [[ "$prefix" =~ ^[0-9]{1,2}$ ]] && (( 10#$prefix <= 32 )) || return 1
    local -a octets=()
    IFS=. read -r -a octets <<< "$address"
    [[ "${#octets[@]}" == 4 ]] || return 1
    for octet in "${octets[@]}"; do
        [[ "$octet" =~ ^[0-9]{1,3}$ ]] || return 1
        (( 10#$octet <= 255 )) || return 1
    done
    return 0
}

# Друкує першу та останню адресу підмережі у вигляді десяткових чисел.
# Потрібно, щоб перевірити перетин двох мереж без зовнішніх утиліт.
cidr_bounds() {
    local cidr="$1" ip prefix value=0 mask octet
    local -a octets=()
    ip="${cidr%/*}" prefix="${cidr#*/}"
    IFS=. read -r -a octets <<< "$ip"
    for octet in "${octets[@]}"; do value=$((value * 256 + 10#$octet)); done
    if (( 10#$prefix == 0 )); then mask=0; else mask=$(( (0xFFFFFFFF << (32 - 10#$prefix)) & 0xFFFFFFFF )); fi
    printf '%s %s\n' "$((value & mask))" "$(( (value & mask) | (0xFFFFFFFF ^ mask) ))"
}

# Перевіряє формат обох підмереж і забороняє їх перетин.
# Frontend і proxy — різні мережі: інакше Docker може обрати непередбачуваний маршрут.
validate_networks() {
    valid_cidr "$FRONTEND_SUBNET" || die "Некоректний FRONTEND_SUBNET: $FRONTEND_SUBNET"
    valid_cidr "$PROXY_SUBNET" || die "Некоректний PROXY_SUBNET: $PROXY_SUBNET"
    local frontend_first frontend_last proxy_first proxy_last
    read -r frontend_first frontend_last < <(cidr_bounds "$FRONTEND_SUBNET")
    read -r proxy_first proxy_last < <(cidr_bounds "$PROXY_SUBNET")
    if (( frontend_first <= proxy_last && proxy_first <= frontend_last )); then
        die "FRONTEND_SUBNET $FRONTEND_SUBNET перетинається з PROXY_SUBNET $PROXY_SUBNET"
    fi
}

# Перевіряє Docker, DNS і наявність спільної proxy-мережі до створення файлів.
# У режимі --no-start перевірки пропускаються: користувач хоче лише згенерувати стек.
validate_docker_preflight() {
    if [[ "$NO_START" == false ]]; then
        command -v docker >/dev/null 2>&1 || die "Потрібно встановити Docker"
        docker compose version >/dev/null 2>&1 || die "Потрібен Docker Compose v2"
        docker info >/dev/null 2>&1 || die "Docker daemon недоступний поточному користувачу"
        # Сайт із --central-proxy не створює мережу сам: її має створити central proxy.
        if [[ "$DEPLOY_VARIANT" == internet-central-proxy && "$INIT_PROXY" != true ]]; then
            docker network inspect "$PROXY_NETWORK" >/dev/null 2>&1 ||
                die "Docker-мережу $PROXY_NETWORK не знайдено; спочатку створіть central proxy"
            local proxy_network_subnet
            proxy_network_subnet="$(docker network inspect --format '{{range .IPAM.Config}}{{.Subnet}}{{end}}' "$PROXY_NETWORK")"
            [[ "$proxy_network_subnet" == "$PROXY_SUBNET" ]] ||
                die "Підмережа central proxy ($proxy_network_subnet) не збігається з PROXY_SUBNET ($PROXY_SUBNET)"
        fi
        # Для власного Traefik перевіряємо DNS A-запис, інакше Let's Encrypt не видасть сертифікат.
        # Staging і --force дозволяють працювати без публічного DNS під час тестів.
        if [[ "$DEPLOY_VARIANT" == internet-own-traefik && "$INIT_PROXY" != true && "$ACME_STAGING" != true ]] &&
            ! getent ahostsv4 "$DOMAIN" >/dev/null 2>&1 && [[ "$FORCE" != true ]]; then
            die "Домен $DOMAIN не має доступного DNS A-запису; перевірте DNS або використайте --force"
        fi
    fi
}

# Перевіряє злиту Compose-конфігурацію до запуску контейнерів.
# Для central proxy використовується окремий compose.proxy.yml і .env.proxy.
validate_compose() {
    if ! command -v docker >/dev/null 2>&1 || ! docker compose version >/dev/null 2>&1; then
        [[ "$NO_START" == true ]] && return 0
        die "Неможливо перевірити Docker Compose"
    fi
    if [[ "$INIT_PROXY" == true ]]; then
        (cd "$INSTALL_DIR" && docker compose --env-file .env.proxy -f compose.proxy.yml config --quiet) ||
            die "Не вдалося перевірити конфігурацію центрального proxy"
    else
        (cd "$INSTALL_DIR" && docker compose config --quiet) || die "Не вдалося перевірити конфігурацію Docker Compose"
    fi
}

# Запускає Compose-сервіс/стек і чекає на готовність всіх сервісів.
compose_up_wait() {
    local dir="$1"
    if ! (cd "$dir" && docker compose up -d --wait --wait-timeout 180); then
        die "Не вдалося запустити Compose-стек у $dir"
    fi
}

# Запускає центральний Traefik і чекає, доки healthcheck не підтвердить готовність.
compose_up_wait_proxy() {
    local dir="$1"
    if ! (cd "$dir" && docker compose --env-file .env.proxy -f compose.proxy.yml up -d --wait --wait-timeout 180); then
        die "Не вдалося запустити central proxy у $dir"
    fi
}

# Виконує nginx -t у тимчасовому контейнері, не запускаючи весь стек.
# У --no-start або без Docker перевірка неможлива, тому вона м’яко пропускається.
check_nginx_config() {
    if [[ "$NO_START" == true ]]; then
        return 0
    fi
    if ! command -v docker >/dev/null 2>&1; then
        return 0
    fi
    # Nginx -t вимагає резолвований upstream, а WordPress-сервіс не стартував ще до перевірки.
    # Тому для синтаксичної перевірки підключаємо тимчасовий /etc/hosts з адресою upstream.
    local hosts_file
    hosts_file="$(mktemp)"
    printf '127.0.0.1 wordpress\n' > "$hosts_file"
    if ! (cd "$INSTALL_DIR" && docker compose run --rm --no-deps -v "$hosts_file:/etc/hosts" --entrypoint nginx nginx -t); then
        rm -f "$hosts_file"
        die "Згенерований Nginx-конфіг не проходить перевірку"
    fi
    rm -f "$hosts_file"
}
