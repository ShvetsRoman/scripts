# Домашній WordPress-стек

Інсталятор створює окремий Docker Compose стек для кожного сайта. `--mode` і `--site` незалежні: будь-який профіль сайта можна розгорнути як у LAN, так і в Internet.

## Швидкий запуск

Спершу створіть конфігурацію сайту з шаблону:

```bash
cp configs/sites/templates.conf configs/sites/my-site.conf
```

`configs/sites/templates.conf` містить усі підтримувані параметри з поясненнями українською. Після копіювання задайте щонайменше `LAN_DOMAIN`, `PUBLIC_DOMAIN`, `ADMIN_EMAIL` і, за потреби, `SITE_TITLE`. Конфіг самодостатній: окремих `defaults` чи профілів режиму немає.

### LAN

```bash
./wordpress-stack.sh --mode lan --site my-site
```

Використовується `LAN_DOMAIN` з конфігу (типово `wp.home.arpa`); налаштуйте локальний DNS або hosts-файл клієнтів. Nginx публікує HTTP на порту 80. Якщо порт 80 зайнятий, інсталятор автоматично обере вільний порт із діапазону 8080–8099; явно задати інший порт можна через `--nginx-port 8088` (відкриватиметься `http://wp.home.arpa:8088`). Порт зберігається у конфігурації при повторному запуску. Для нового сайта підмережа frontend обирається автоматично; за потреби її можна зафіксувати через `--frontend-subnet 172.29.50.0/24`.

#### Кілька LAN-сайтів

Кожен LAN-сайт — окремий стек зі своєю базою даних, каталогом і контейнерами; спільного proxy в LAN-режимі немає. Порт 80 на хості може займати лише один сайт, тому решті призначайте вільні порти 8080–8099. Приклад трьох сайтів:

| Сайт | `PROJECT_NAME` | `LAN_DOMAIN` | `NGINX_HOST_PORT` | `FRONTEND_SUBNET` | Каталог |
|---|---|---|---|---|---|
| blog | `wp-blog` | `blog.wp.home.arpa` | `80` | `172.29.51.0/24` | `~/sites/blog` |
| shop | `wp-shop` | `shop.wp.home.arpa` | `8080` | `172.29.52.0/24` | `~/sites/shop` |
| landing | `wp-landing` | `landing.wp.home.arpa` | `8081` | `172.29.53.0/24` | `~/sites/landing` |

Порти краще задавати явно в конфігах. Автовибір 8080–8099 спрацьовує лише тоді, коли порт 80 уже зайнятий у момент генерації: якщо згенерувати всі сайти з `--no-start`, вони можуть отримати однаковий порт 80 і впасти з `address already in use` під час `make up`. У кожного сайту мають бути унікальними `PROJECT_NAME`, `INSTALL_DIR` і `FRONTEND_SUBNET`.

`LAN_DOMAIN` може бути різним або однаковим для всіх сайтів; якщо порт не 80, він входить у `SITE_URL`. Імена мають розв'язуватися на сервері (для `make healthcheck`) і на клієнтах — локальним DNS або файлом `hosts`:

```text
192.168.1.50  blog.wp.home.arpa shop.wp.home.arpa landing.wp.home.arpa
```

### Internet із власним Traefik

```bash
./wordpress-stack.sh --mode internet --site my-site \
  --domain example.com --email you@example.com
```

Використовується `PUBLIC_DOMAIN` з конфігу; `--domain` може тимчасово його перекрити. Домен має вказувати на сервер, а порти 80 і 443 мають бути доступні з Інтернету. Для пробного випуску сертифіката додайте `--staging`.

### Internet із центральним Traefik

Спершу створіть центральний proxy, потім під'єднайте до нього сайти:

```bash
./wordpress-stack.sh --mode internet --site my-site \
  --email you@example.com --init-proxy --dir ~/wp-proxy
./wordpress-stack.sh --mode internet --site other-site --central-proxy
```

Прапорець `--no-traefik` видалено; замість нього використовуйте `--central-proxy`. Центральний proxy має займати 80/443, а його мережева назва має збігатися з `PROXY_NETWORK`. Зберігайте proxy в окремому каталозі та не запускайте кілька proxy одночасно на тих самих портах. У каталозі proxy доступні `make status`, `make logs`, `make restart` і `make healthcheck`; `make down` зупиняє proxy, тому всі підключені сайти стають недоступними. Для тестових сертифікатів використовуйте `--staging` під час створення proxy; цей прапорець сайта, підключеного через `--central-proxy`, не змінює спільний proxy. Не перемикайте вже працюючий proxy зі staging на production зі спільним `acme.json`: створіть окреме сховище/інстанс або виконайте міграцію сертифікатів окремо.

Якщо `--dir` не задано, використовується `INSTALL_DIR` з конфігу сайту; якщо й там порожньо, — `~/<назва сайту>`. Каталог можна задати у формі `~/...`, `$HOME/...`, `${HOME}/...`, `${PROJECT_NAME}/...` або `$PROJECT_NAME/...`. `--dir` має пріоритет над значенням `INSTALL_DIR`. Паролі створюються випадково й зберігаються у `.env` із правами `0600`; повторний запуск зберігає секрети. Пароль адміністратора можна задати без запису в історію shell через stdin:

```bash
printf '%s\n' 'довгий-надійний-пароль' |
  ./wordpress-stack.sh --mode lan --site my-site --wp-password-stdin
```

Потрібно щонайменше 16 символів. Для наявного сайта оновлення пароля виконується лише разом із `--force`; передавайте його через захищений канал, бо пароль зберігається у приватному `.env` і передається в Docker environment.

## Конфігурації

```text
configs/
├── sites/templates.conf      # еталон із повним переліком параметрів сайту
└── sites/*.conf              # повний самодостатній конфіг конкретного сайта
```

Файли мають формат `KEY=value`, читаються як дані та не виконуються як shell-код. Порядок пріоритету: конфіг сайта → CLI. Кожен параметр у configs пояснено українським коментарем.

Один конфіг можна розгорнути в трьох варіантах:

| Варіант | Команда | TLS |
|---|---|---|
| LAN | `--mode lan` | без TLS, Nginx публікує HTTP |
| Internet із власним Traefik | `--mode internet` | власний Traefik, Let's Encrypt |
| Internet із центральним Traefik | `--mode internet --central-proxy` | спільний proxy, Let's Encrypt |

Варіант зберігається у `.env` як `DEPLOY_VARIANT`. Зміна варіанта або домену наявної інсталяції потребує `--force`.

## Приклади

### 1. Новий LAN-сайт

```bash
cp configs/sites/templates.conf configs/sites/blog.conf

# У configs/sites/blog.conf змініть:
# PROJECT_NAME=wp-blog
# LAN_DOMAIN=blog.home.arpa
# PUBLIC_DOMAIN=blog.example.com
# ADMIN_EMAIL=you@example.com

./wordpress-stack.sh --mode lan --site blog --no-start
```

Після `--no-start` у каталозі `~/blog` будуть `.env`, `compose.yml`, `compose.override.yml`, `config/`, `scripts/` і `data/`. Запуск:

```bash
cd ~/blog
make up
```

### 2. Кілька LAN-сайтів (три сайти)

```bash
cp configs/sites/templates.conf configs/sites/blog.conf
cp configs/sites/templates.conf configs/sites/shop.conf
cp configs/sites/templates.conf configs/sites/landing.conf
```

У кожному конфігу задайте власні значення (решта ключів лишається з шаблону):

```bash
# configs/sites/blog.conf
INSTALL_DIR=~/sites/blog
PROJECT_NAME=wp-blog
LAN_DOMAIN=blog.wp.home.arpa
NGINX_HOST_PORT=80
FRONTEND_SUBNET=172.29.51.0/24

# configs/sites/shop.conf
INSTALL_DIR=~/sites/shop
PROJECT_NAME=wp-shop
LAN_DOMAIN=shop.wp.home.arpa
NGINX_HOST_PORT=8080
FRONTEND_SUBNET=172.29.52.0/24

# configs/sites/landing.conf
INSTALL_DIR=~/sites/landing
PROJECT_NAME=wp-landing
LAN_DOMAIN=landing.wp.home.arpa
NGINX_HOST_PORT=8081
FRONTEND_SUBNET=172.29.53.0/24
```

Також задайте `ADMIN_EMAIL` (значення з шаблону — заглушка `admin@example.com`) і, за бажанням, `SITE_TITLE`.

`ENABLE_HSTS=false` має лишатися вимкненим: у LAN-режимі HSTS заборонений. Запускайте сайти послідовно, щоб перший зайняв порт 80, а наступні — свої явно задані порти:

```bash
./wordpress-stack.sh --mode lan --site blog
./wordpress-stack.sh --mode lan --site shop
./wordpress-stack.sh --mode lan --site landing
```

Кожен запуск створює свій каталог, піднімає стек і виконує початкове встановлення WordPress. Пароль адміністратора генерується окремо для кожного сайту й зберігається у його `.env`.

Перед перевіркою додайте всі три імена в локальний DNS або `/etc/hosts` на сервері й клієнтах, інакше `curl` і `make healthcheck` не розв'яжуть адресу.

Перевірка:

```bash
curl -I http://blog.wp.home.arpa
curl -I http://shop.wp.home.arpa:8080
curl -I http://landing.wp.home.arpa:8081

cd ~/sites/blog && make healthcheck
cd ~/sites/shop && make healthcheck
docker compose ls          # проєкти wp-blog, wp-shop, wp-landing
```

Порт можна задати й без редагування конфігу; значення збережеться в `.env`:

```bash
./wordpress-stack.sh --mode lan --site shop --nginx-port 8080
```

### 3. Internet із власним Traefik

```bash
# Домен має вже вказувати A-записом на цей сервер.
./wordpress-stack.sh --mode internet --site blog --domain blog.example.com --email you@example.com

# Спочатку перевірка на staging-сертифікаті:
./wordpress-stack.sh --mode internet --site blog --staging
```

Перевірка після запуску:

```bash
curl -I https://blog.example.com
cd ~/blog && make status
```

### 4. Кілька сайтів через центральний Traefik

```bash
# 1. Один спільний proxy на весь хост.
./wordpress-stack.sh --mode internet --site proxy \
  --dir ~/wp-proxy --email you@example.com --init-proxy

# 2. Кожен сайт підключається до нього без власних 80/443.
./wordpress-stack.sh --mode internet --site blog --central-proxy
./wordpress-stack.sh --mode internet --site shop --central-proxy

# 3. Перевірка proxy і сайтів.
cd ~/wp-proxy && make healthcheck
curl -I https://blog.example.com
curl -I https://shop.example.com
```

### 5. Перемикання варіанта наявного сайта

```bash
# LAN → Internet із власним Traefik. Без --force буде помилка.
./wordpress-stack.sh --mode internet --site blog --force --domain blog.example.com --email you@example.com

# Internet-власний → Internet-центральний.
./wordpress-stack.sh --mode internet --site blog --central-proxy --force
```

Після перемикання перевірте `.env`:

```bash
grep -E 'DEPLOY_MODE|DEPLOY_VARIANT|SITE_DOMAIN' ~/blog/.env
```

### 6. Перекриття окремих значень без редагування конфігу

```bash
# Інший LAN-порт лише для цього запуску.
./wordpress-stack.sh --mode lan --site blog --nginx-port 8088

# Інша підмережа frontend.
./wordpress-stack.sh --mode lan --site blog --frontend-subnet 172.29.60.0/24

# Інший пароль адміністратора через stdin, без сліду в history.
printf '%s\n' 'довгий-надійний-пароль' |
  ./wordpress-stack.sh --mode lan --site blog --wp-password-stdin
```

### 7. Додаткові сервіси

```bash
# Redis object cache.
./wordpress-stack.sh --mode lan --site blog --enable-redis

# Щоденний backup через системний cron.
./wordpress-stack.sh --mode lan --site blog --enable-cron

# Fail2ban для SSH і перевищення ліміту /wp-login.php.
./wordpress-stack.sh --mode internet --site blog --enable-fail2ban
```

### 8. Що робити після помилки

```bash
# Перевірити, який варіант уже збережено.
grep DEPLOY_VARIANT ~/blog/.env

# Перевірити compose без запуску.
cd ~/blog && make config

# Подивитися підсумок генерації без старту.
./wordpress-stack.sh --mode internet --site blog --no-start
```

Типові причини:

| Помилка | Причина | Що зробити |
|---|---|---|
| `відсутній обов'язковий ключ` | конфіг неповний | скопіюйте `templates.conf` і задайте ключ |
| `У конфігу ... невідомий ключ` | залишився старий `SITE_DOMAIN`/`ENABLE_TRAEFIK` | видаліть похідні ключі |
| `Для Internet задайте PUBLIC_DOMAIN` | немає домену | задайте `PUBLIC_DOMAIN` або `--domain` |
| `ENABLE_HSTS можна вмикати лише в Internet` | HSTS у LAN | вимкніть HSTS або запустіть `--mode internet` |
| `Docker-мережу wp_proxy не знайдено` | немає central proxy | спочатку `--init-proxy` |
| `У каталозі вже є central proxy` | повторний `--init-proxy` | додайте `--force` або інший `--dir` |
| `address already in use` для порту 80 | кілька LAN-сайтів отримали однаковий `NGINX_HOST_PORT`, наприклад після генерації з `--no-start` | задайте різні `NGINX_HOST_PORT` і повторіть `make config` / `make up` |
| `Сайт не відповідає за адресою ...` у `make healthcheck` | LAN-ім'я не розв'язується на хості | додайте запис у `/etc/hosts` або локальний DNS |
| `--central-proxy` без Internet | неправильний режим | додайте `--mode internet` |
| `--no-traefik` | прапорець видалено | використовуйте `--central-proxy` |

## Попередня генерація без запуску

```bash
./wordpress-stack.sh --mode lan --site my-site --no-start
```

Створюються конфігурація, секрети та runtime-скрипти; контейнери не запускаються. Якщо Docker Compose встановлено, злитий YAML перевіряється командою `docker compose config`.

Приклад підсумку:

```text
[INFO] Режим: internet; варіант: internet-own-traefik; домен: blog.example.com
[INFO] TLS: власний Traefik сайту (мережа wp-blog_frontend)
[INFO] HSTS: false; secure cookie: 1
[INFO] Файли створено в /home/user/blog; контейнери не запускалися
```

## Опціональні функції

- `--enable-redis` — Redis object cache, окремий пароль і профіль Compose.
- `--enable-cron` — розклад резервних копій; потребує root.
- `--enable-fail2ban` — jail для SSH і перевищення ліміту спроб входу до WordPress (HTTP 429 на POST `/wp-login.php`); потребує root, systemd та попередньо встановленого Fail2ban. Для Nginx bind-mount використовується polling backend.
- `--manage-firewall` наразі навмисно відхиляється: налаштовуйте firewall окремо штатним засобом вашої системи, щоб інсталятор не конфліктував із чинними правилами.
- Конфіг сайту підтримує `WORDPRESS_LANG_INSTALL`, `WORDPRESS_THEMES_INSTALL`, `WORDPRESS_THEMES_ACTIVATE` і `WORDPRESS_PLUGINS_INSTALL`.

## Керування після встановлення

З каталогу сайта:

```bash
make status
make logs
make wp CMD="plugin list"
make backup
make restore BACKUP=wp-site-full-20261120-030000-000000000.tar.gz
make healthcheck
make down
```

`make backup` створює архів бази даних і, за замовчуванням (`BACKUP_INCLUDE_FILES=true`), файлів `data/wordpress` в одному приватному `.tar.gz`. Для копії лише бази встановіть `BACKUP_INCLUDE_FILES=false`. `make restore` приймає як повний `.tar.gz`, так і окремий `.sql.gz`; повне відновлення перезаписує базу й файли сайту, тому перед ним є підтвердження. Копіюйте резервні копії на інший пристрій.

База даних — MariaDB (`MYSQL_IMAGE=mariadb:11.4`): сервер і клієнт у контейнері WP-CLI сумісні, тому `make wp CMD="db check"`, `make backup` і `make restore` працюють без TLS-винятків. Підготовка до бази під час встановлення використовує PHP-драйвер mysqli, а дампи створюються через `mariadb-dump`.

## Перехід з MySQL на MariaDB

Стек використовує MariaDB 11.4 (`MYSQL_IMAGE=mariadb:11.4`). Каталог даних MariaDB несумісний із каталогом MySQL 8, тому для наявного сайту, створеного з `mysql:8.4`, порядок такий:

1. До оновлення створіть резервну копію ще на MySQL: `make backup` (файл `backups/*.tar.gz`).
2. Зупиніть сайт: `make down`.
3. Перейменуйте старий каталог даних: `mv data/mysql data/mysql.old`.
4. Запустіть стек із новим образом: `make up`.
5. Відновіть дані з копії: `make restore BACKUP=<файл>.tar.gz`.
6. Перевірте сайт і `make wp CMD="db check"`; після успіху каталог `data/mysql.old` можна видалити.

Дамп WordPress сумісний між MySQL 8 і MariaDB 11; нестандартні типи даних чи плагіни перевіряйте окремо. Новий сайт не потребує міграції: MariaDB ініціалізується автоматично.

## Безпека та обмеження

- Зберігайте `.env`, `data/`, `backups/` і `letsencrypt/` приватними.
- У центральному proxy Nginx довіряє `X-Forwarded-For` лише від підмереж Traefik і proxy. Власні LAN стеки не довіряють forwarded-заголовкам.
- Ротація журналів копіює й обрізає відкриті файли Nginx без перезапуску; Fail2ban перевіряє журнали через polling.
- Не використовуйте однаковий `--dir` для різних сайтів.
- Передайте `--force` лише тоді, коли свідомо змінюєте режим або домен наявної інсталяції.
- Nginx і PHP-FPM не публікують власні порти в Internet-режимі з Traefik; база даних не має опублікованого порту.
- Зміна образів або ресурсних лімітів у наявній інсталяції вимагає повторного запуску інсталятора чи ручного редагування з подальшим `make config`.
