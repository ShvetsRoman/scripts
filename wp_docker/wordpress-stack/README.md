# Домашній WordPress-стек

Інсталятор створює окремий Docker Compose стек для кожного сайта. `--mode` і `--site` незалежні: будь-який профіль сайта можна розгорнути як у LAN, так і в Internet.

## Швидкий запуск

### LAN

```bash
./wordpress-stack.sh --mode lan --site site-test-1
```

Домен типово `wp.home.arpa`; налаштуйте локальний DNS або hosts-файл клієнтів. Nginx публікує HTTP на порту 80. Якщо порт 80 зайнятий, інсталятор автоматично обере вільний порт із діапазону 8080–8099; явно задати інший порт можна через `--nginx-port 8088` (відкриватиметься `http://wp.home.arpa:8088`). Порт зберігається у конфігурації при повторному запуску. Для нового сайта підмережа frontend обирається автоматично; за потреби її можна зафіксувати через `--frontend-subnet 172.29.50.0/24`.

### Internet із власним Traefik

```bash
./wordpress-stack.sh --mode internet --site site-test-1 \
  --domain example.com --email you@example.com
```

Домен має вказувати на сервер, а порти 80 і 443 мають бути доступні з Інтернету. Для пробного випуску сертифіката додайте `--staging`.

### Internet із центральним Traefik

Спершу створіть центральний proxy, потім під'єднайте до нього сайти:

```bash
./wordpress-stack.sh --mode internet --site site-test-1 \
  --domain proxy.example.com --email you@example.com --init-proxy --dir ~/wp-proxy
./wordpress-stack.sh --mode internet --site site-test-2 \
  --domain site.example.com --email you@example.com --no-traefik
```

Центральний proxy має займати 80/443, а його мережева назва має збігатися з `PROXY_NETWORK`. Зберігайте proxy в окремому каталозі та не запускайте кілька proxy одночасно на тих самих портах. У каталозі proxy доступні `make status`, `make logs`, `make restart` і `make healthcheck`; `make down` зупиняє proxy, тому всі підключені сайти стають недоступними. Для тестових сертифікатів використовуйте `--staging` під час створення proxy; цей прапорець сайта, підключеного через `--no-traefik`, не змінює спільний proxy. Не перемикайте вже працюючий proxy зі staging на production зі спільним `acme.json`: створіть окреме сховище/інстанс або виконайте міграцію сертифікатів окремо.

Якщо `--dir` не задано, файли сайта створюються у `~/НАЗВА_САЙТУ`. Паролі створюються випадково й зберігаються у `.env` із правами `0600`; повторний запуск зберігає секрети. Пароль адміністратора можна задати без запису в історію shell через stdin: `printf '%s\\n' 'довгий-надійний-пароль' | ./wordpress-stack.sh --mode lan --site site-test-1 --wp-password-stdin`. Потрібно щонайменше 16 символів. Для наявного сайта оновлення пароля виконується лише разом із `--force`; передавайте його через захищений канал, бо пароль зберігається у приватному `.env` і передається в Docker environment.

## Конфігурації

```text
configs/
├── defaults/defaults.conf    # спільні образи, ліміти, підмережі та поведінка
├── profiles/lan.conf         # локальна адреса і HTTP
├── profiles/internet.conf    # домен, HTTPS, HSTS та ACME
└── sites/*.conf              # назва, адміністратор і функції сайта
```

Файли мають формат `KEY=value`, читаються як дані та не виконуються як shell-код. Порядок пріоритету: defaults → mode profile → site → CLI. Кожен параметр у configs пояснено українським коментарем.

## Попередня генерація без запуску

```bash
./wordpress-stack.sh --mode lan --site site-test-1 --no-start
```

Створюються конфігурація, секрети та runtime-скрипти; контейнери не запускаються. Якщо Docker Compose встановлено, злитий YAML перевіряється командою `docker compose config`.

## Опціональні функції

- `--enable-redis` — Redis object cache, окремий пароль і профіль Compose.
- `--enable-cron` — розклад резервних копій; потребує root.
- `--enable-fail2ban` — jail для SSH і невдалих POST-запитів до WordPress login; потребує root, systemd та попередньо встановленого Fail2ban. Для Nginx bind-mount використовується polling backend.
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

## Безпека та обмеження

- Зберігайте `.env`, `data/`, `backups/` і `letsencrypt/` приватними.
- У центральному proxy Nginx довіряє `X-Forwarded-For` лише від підмереж Traefik і proxy. Власні LAN стеки не довіряють forwarded-заголовкам.
- Ротація журналів копіює й обрізає відкриті файли Nginx без перезапуску; Fail2ban перевіряє журнали через polling.
- Не використовуйте однаковий `--dir` для різних сайтів.
- Передайте `--force` лише тоді, коли свідомо змінюєте режим або домен наявної інсталяції.
- Nginx і PHP-FPM не публікують власні порти в Internet-режимі з Traefik; база даних не має опублікованого порту.
- Зміна образів або ресурсних лімітів у наявній інсталяції вимагає повторного запуску інсталятора чи ручного редагування з подальшим `make config`.
