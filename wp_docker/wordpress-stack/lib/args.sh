#!/usr/bin/env bash
# Розбираємо параметри командного рядка та показуємо довідку.
# shellcheck disable=SC2034

usage() {
    cat <<'EOF'
Використання:
  ./wordpress-stack.sh --mode lan|internet --site НАЗВА [параметри]

Обов'язкові параметри:
  --mode РЕЖИМ          Режим розгортання: lan або internet
  --site НАЗВА          Файл configs/sites/НАЗВА.conf

Параметри Internet:
  --domain ДОМЕН        Публічний домен (обов'язковий для Internet)
  --email EMAIL         Email Let's Encrypt (обов'язковий для Internet)

Загальні параметри:
  --dir ШЛЯХ            Каталог встановлення (типово: ~/НАЗВА)
  --project-name НАЗВА  Ім'я проєкту Docker Compose
  --nginx-port ПОРТ     HTTP-порт Nginx на хості (типово: 80 або вільний 8080+, лише LAN)
  --frontend-subnet CIDR Підмережа внутрішньої мережі сайта (типово: унікальна 172.29.x.0/24)
  --title НАЗВА         Назва сайту WordPress
  --wp-user НАЗВА       Ім'я адміністратора WordPress
  --wp-password-stdin   Прочитати пароль адміністратора зі stdin (мінімум 16 символів)
  --admin-email EMAIL   Email адміністратора
  --staging             Використовувати тестовий ACME-сервер
  --enable-redis        Увімкнути кеш Redis
  --enable-cron         Установити щоденний backup і ротацію логів (root)
  --enable-fail2ban     Установити захист SSH і входу WordPress (root)
  --manage-firewall     Відхилено: firewall налаштуйте окремо на хості
  --init-proxy          Створити central Traefik (потрібні --site, --dir, --domain, --email)
  --no-traefik          Приєднати Internet-сайт до вже наявного central proxy
  --no-start            Створити та перевірити конфігурацію без запуску сервісів
  --force               Дозволити змінити режим або домен наявного сайта
  -h, --help            Показати цю довідку
EOF
}

# Встановлюємо явні початкові значення, щоб конфіги не успадковували оточення shell.
init_options() {
    MODE="" SITE="" DOMAIN="" DOMAIN_CLI="" EMAIL="" INSTALL_DIR=""
    PROJECT_NAME_OVERRIDE="" TITLE_OVERRIDE="" ADMIN_USER_OVERRIDE="" ADMIN_EMAIL_OVERRIDE=""
    NGINX_HOST_PORT_OVERRIDE="" FRONTEND_SUBNET_OVERRIDE="" WP_PASSWORD_OVERRIDE="" SSH_PORT_CLI=""
    NO_START=false FORCE=false NO_TRAEFIK_CLI=false INIT_PROXY=false STAGING_CLI=false
    REDIS_CLI=false CRON_CLI=false FAIL2BAN_CLI=false FIREWALL_CLI=false
    PROJECT_DIR_EXPLICIT=false WP_PASSWORD_STDIN_REQUESTED=false PORT_PRESERVED=false
}

parse_args() {
    while (($#)); do
        case "$1" in
            --mode|--site|--domain|--email|--dir|--project-name|--title|--wp-user|--admin-email|--ssh-port|--nginx-port|--frontend-subnet)
                (($# >= 2)) || die "Параметр $1 потребує значення"
                case "$1" in
                    --mode) [[ -n "$2" ]] || die "--mode не може бути порожнім"; MODE="$2" ;;
                    --site) [[ -n "$2" ]] || die "--site не може бути порожнім"; SITE="$2" ;;
                    --domain) [[ -n "$2" ]] || die "--domain не може бути порожнім"; DOMAIN="$2"; DOMAIN_CLI="$2" ;;
                    --email) [[ -n "$2" ]] || die "--email не може бути порожнім"; EMAIL="$2" ;;
                    --dir) [[ -n "$2" ]] || die "--dir не може бути порожнім"; INSTALL_DIR="$2"; PROJECT_DIR_EXPLICIT=true ;;
                    --project-name) [[ -n "$2" ]] || die "--project-name не може бути порожнім"; PROJECT_NAME_OVERRIDE="$2" ;;
                    --title) [[ -n "$2" ]] || die "--title не може бути порожнім"; TITLE_OVERRIDE="$2" ;;
                    --wp-user) [[ -n "$2" ]] || die "--wp-user не може бути порожнім"; ADMIN_USER_OVERRIDE="$2" ;;
                    --admin-email) [[ -n "$2" ]] || die "--admin-email не може бути порожнім"; ADMIN_EMAIL_OVERRIDE="$2" ;;
                    --ssh-port) [[ -n "$2" ]] || die "--ssh-port не може бути порожнім"; SSH_PORT_CLI="$2" ;;
                    --nginx-port) [[ -n "$2" ]] || die "--nginx-port не може бути порожнім"; NGINX_HOST_PORT_OVERRIDE="$2" ;;
                    --frontend-subnet) [[ -n "$2" ]] || die "--frontend-subnet не може бути порожнім"; FRONTEND_SUBNET_OVERRIDE="$2"; FRONTEND_SUBNET="$2" ;;
                esac
                shift 2
                ;;
            --wp-password-stdin)
                [[ "$WP_PASSWORD_STDIN_REQUESTED" != true ]] || die "--wp-password-stdin можна вказати лише один раз"
                WP_PASSWORD_STDIN_REQUESTED=true
                shift
                ;;
            --staging) STAGING_CLI=true; shift ;;
            --enable-redis) REDIS_CLI=true; shift ;;
            --enable-cron) CRON_CLI=true; shift ;;
            --enable-fail2ban) FAIL2BAN_CLI=true; shift ;;
            --manage-firewall) FIREWALL_CLI=true; shift ;;
            --no-traefik) NO_TRAEFIK_CLI=true; shift ;;
            --init-proxy) INIT_PROXY=true; shift ;;
            --no-start) NO_START=true; shift ;;
            --force) FORCE=true; shift ;;
            -h|--help) usage; exit 0 ;;
            *) die "Невідомий параметр: $1" ;;
        esac
    done
    if [[ "$WP_PASSWORD_STDIN_REQUESTED" == true ]]; then
        IFS= read -r WP_PASSWORD_OVERRIDE || die "Не вдалося прочитати пароль зі стандартного вводу"
    fi
}
