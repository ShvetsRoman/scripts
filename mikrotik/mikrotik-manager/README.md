# MikroTik Manager

Універсальний менеджер конфігурацій MikroTik RouterOS для кількох роутерів.
Кожен роутер — окремий профіль `routers/<ім'я>/` зі своїм `config.rsc`;
`setup.sh` перевіряє параметри, завантажує файл і за потреби виконує
`reset-configuration` з автоматичним імпортом.

Резервні копії **не створюються автоматично** — бекап робиться вручну.

## Структура

```
mikrotik-manager/
├── setup.sh                    # завантаження та застосування профілю
├── tools/validate-router.py    # єдина перевірка параметрів config.rsc
├── routers/
│   ├── hap-ac/                 # профіль: config.rsc, meta, expect.conf
│   └── vbox-test/
├── templates/router/           # шаблон нового профілю = повна конфігурація hap-ac
└── tests/
    ├── test-local.sh           # локальні сценарії з mock SSH/SCP
    └── test-rsc-static.py      # статичні перевірки RSC
```

`routers/<ім'я>/meta` містить один рядок `description=...` для `--list`.
`routers/<ім'я>/expect.conf` описує профільно-специфічні очікування
для статичних тестів.

## Вимоги

- Bash 5+
- `python3` (валідатор і тести)
- `ssh` і `scp`
- `sshpass` — лише для парольної SSH-автентифікації

Arch Linux:

```bash
sudo pacman -S openssh python
# за потреби:
sudo pacman -S sshpass
```

## Швидкий старт

Показати доступні профілі:

```bash
./setup.sh --list
```

Створити новий профіль зі шаблону `templates/router`:

```bash
./setup.sh --new my-router
```

Шаблон — це не порожній скелет, а повна робоча конфігурація рівня
`routers/hap-ac`: firewall/bruteforce/NAT, Wi-Fi, VLAN/trunk, WireGuard,
QoS Guest і mDNS. Після створення адаптуйте параметри під конкретний
пристрій (порти, `wifiDriver`, імена радіо, SSID, мережі).

Перевірити всі профілі локально (без мережі):

```bash
./setup.sh --check
```

Команда проходить через той самий валідатор
`tools/validate-router.py`, що й dry-run, і перевіряє кожен профіль з
каталогу `routers/`; при наявності помилок завершення йде з кодом 1.

Перевірка одного профілю:

```bash
./setup.sh --check --name hap-ac
```

Перевірити параметри та побачити план без SSH/SCP:

```bash
./setup.sh --name hap-ac --dry-run
```

Завантажити файл без застосування (лише чиста установка):

```bash
./setup.sh --name hap-ac --key ~/.ssh/id_ed25519
```

Цей режим лише копіює `config.rsc` на роутер і не застосовує його.
Профілі загалом неідемпотентні: зміни застосовуйте через `--reset`.

Парольна автентифікація (потрібен `sshpass`):

```bash
./setup.sh --name hap-ac
```

Деструктивний reset із подальшим автоматичним імпортом:

```bash
./setup.sh --name hap-ac --reset --key ~/.ssh/id_ed25519
```

`--reset` видаляє поточну конфігурацію і **не створює бекап**
(`skip-backup=yes`). Перед reset зробіть резервну копію вручну.

Повний перелік опцій: `./setup.sh --help`.

## Додати новий роутер

1. Створіть профіль зі шаблону:

   ```bash
   ./setup.sh --new my-router
   ```

   Команда відмовиться перезаписувати наявний каталог і перевірить ім'я
   (`^[a-z0-9][a-z0-9-]*$`). Еквівалент вручну:
   `cp -r templates/router routers/my-router`.

2. Відредагуйте:
   - `routers/my-router/config.rsc` — параметри та конфігурація RouterOS.
     Шаблон успадковує весь набір розділів hap-ac, тому змініть під
     пристрій `wanInterface`, `lanPorts`, `trunkPort`, `wifiDriver`,
     `wifi2GhzInterface`/`wifi5GhzInterface`, SSID, мережі та VLAN;
   - `routers/my-router/meta` — опис для `--list`;
   - `routers/my-router/expect.conf` — обов'язкові/заборонені фрагменти.
     Якщо прибираєте цілий розділ (наприклад, Wi-Fi для пристрою без
     радіо), приберіть і пов'язані очікування.

3. Перевірте:

   ```bash
   ./setup.sh --list
   ./setup.sh --name my-router --dry-run
   python3 tests/test-rsc-static.py
   bash tests/test-local.sh
   ```

Ім'я профілю: малі латинські літери, цифри та дефіс (`^[a-z0-9-]+$`).

## Параметри профілю

`setup.sh` читає прості `:global NAME VALUE` з `config.rsc`.
Типи, діапазони та сумісність перевіряє `tools/validate-router.py`:

- обов'язкові `routerHost`, `routerUser`, `adminUser`;
- порти `routerSshPort`, `routerWinboxPort`, `wgPort` (1..65535);
- `rosVersion` у форматі `major.minor`;
- `configFile` без шляхів і небезпечних символів;
- `trunkPort` не збігається з `wanInterface` чи `lanPorts`;
- IP/CIDR, пули адрес, VLAN ID, імена інтерфейсів;
- сумісність Wi-Fi (`wifiDriver` + діапазони), WireGuard (`wgEndpointMode`),
  bruteforce (`bfPorts`, `bfStageTimeout`, `bfBlacklistTime`) і
  WAN-адміністрування (`wanAdminAddresses`);
- QoS Guest: `enableGuestLimit`, `guestLimitUpload`, `guestLimitDownload`
  у форматі RouterOS (`512k`, `10M`, `1G`); ліміт діє лише при
  `enableGuest=true` і застосовується як агрегатний ліміт + PCQ.

Той самий валідатор викликає `setup.sh` перед будь-якою мережевою дією,
тому нові профілі не потребують правок bash-логіки.

## Секрети

Паролі та ключі задаються у `config.rsc` як плейсхолдери
(`ЗАМІНІТЬ_...`, `CHANGE_ME_...`, `REPLACE_ME_...`).
`setup.sh`:

- у `--dry-run` лише попереджає про незаповнені секрети;
- блокує завантаження з активними плейсхолдерами;
- блокує `--reset` до заміни секретів.

Не додавайте заповнені паролі в git. Для SSH краще використовувати `--key`.

## Перевірки

```bash
bash -n setup.sh
python3 -m py_compile tools/validate-router.py tests/test-rsc-static.py
python3 tests/test-rsc-static.py
bash tests/test-local.sh
for r in routers/*/; do ./setup.sh --name "$(basename "$r")" --dry-run; done
```

`test-local.sh` імітує `ssh`/`scp` у тимчасовому `PATH` і перевіряє порядок
«перевірка → scp → reset», блокування плейсхолдерів і відсутність мережевих
дій при збої SSH.

## Профілі

| Профіль | Опис |
|---|---|
| `hap-ac` | Домашній hAP ac: Wi-Fi, VLAN/trunk, WireGuard, Guest/IoT. Деталі: `routers/hap-ac/README.md` |
| `vbox-test` | Лабораторний CHR у VirtualBox: без Wi-Fi, reset-only. Деталі: `routers/vbox-test/README.md` |

## Обмеження

- Статичні тести не замінюють імпорт у реальний RouterOS/CHR.
- Автоматичних бекапів немає: робіть їх вручну перед `--reset`.
- Профілі загалом неідемпотентні: повторний `/import` без `--reset` створить
  дублікати або завершиться помилкою. Застосовуйте зміни лише через `--reset`.
- Завантаження без `--reset` лише копіює файл і не застосовує конфігурацію;
  `setup.sh` попереджає про це.
- `routers/*/config.rsc` — статичні файли; спільна логіка між профілями
  навмисно не генерується, щоб конфігурацію можна було читати й аудитити.
