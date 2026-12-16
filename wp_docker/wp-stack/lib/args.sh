#!/usr/bin/env bash
# Розбираємо параметри командного рядка та показуємо довідку.
# shellcheck disable=SC2034

# Довідка згрупована за призначенням: спочатку обов’язкові, потім Internet,
# загальні, сервісні та керування наявним сайтом.
usage() {
    cat <<'EOF'
Використання:
  ./wordpress-stack.sh --mode lan|internet --site НАЗВА [параметри]

Обов'язкові параметри:
  --mode РЕЖИМ          Режим розгортання: lan або internet
  --site НАЗВА          Файл configs/sites/НАЗВА.conf

Параметри Internet:
  --domain ДОМЕН        Перекрити PUBLIC_DOMAIN або LAN_DOMAIN для цього запуску
  --email EMAIL         Перекрити ACME_EMAIL для Let's Encrypt

Загальні параметри:
  --dir ШЛЯХ            Каталог встановлення (типово: ~/НАЗВА; підтримуються ~, $HOME, ${HOME}, ${PROJECT_NAME} та $PROJECT_NAME; або з INSTALL_DIR у конфігу)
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
  --init-proxy          Створити центральний Traefik (потрібні --site, --dir, --email)
  --central-proxy       Приєднати Internet-сайт до вже наявного центрального Traefik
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
    NO_START=false FORCE=false CENTRAL_PROXY_CLI=false INIT_PROXY=false STAGING_CLI=false
    REDIS_CLI=false CRON_CLI=false FAIL2BAN_CLI=false FIREWALL_CLI=false
    PROJECT_DIR_EXPLICIT=false WP_PASSWORD_STDIN_REQUESTED=false PORT_PRESERVED=false
}

# Розбирає аргументи без getopt, щоб працювати на мінімальному Bash.
# Значення зберігаються в змінні *_CLI/*_OVERRIDE; конфіг застосується пізніше.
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
            --central-proxy) CENTRAL_PROXY_CLI=true; shift ;;
            --init-proxy) INIT_PROXY=true; shift ;;
            --no-start) NO_START=true; shift ;;
            --force) FORCE=true; shift ;;
            -h|--help) usage; exit 0 ;;
            *) die "Невідомий параметр: $1" ;;
        esac
    done
    # Пароль читаємо після розбору, щоб --wp-password-stdin міг стояти будь-де.
    if [[ "$WP_PASSWORD_STDIN_REQUESTED" == true ]]; then
        IFS= read -r WP_PASSWORD_OVERRIDE || die "Не вдалося прочитати пароль зі стандартного вводу"
    fi
}
