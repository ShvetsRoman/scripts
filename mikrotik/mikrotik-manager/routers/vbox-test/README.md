# Профіль vbox-test

Лабораторний RouterOS CHR у VirtualBox: перевірка конфігурації та
застосування через повне скидання без реального заліза.

## Особливості

- **Wi-Fi відсутній**: CHR не має радіомодулів, блок Wi-Fi не створюється.
- **Reset-only**: профіль неідемпотентний; повторний `/import` без
  `--reset` створить дублікати або завершиться помилкою. Зміни
  застосовуються повним скиданням роутера.
- **NAT**: маскарадить усе з WAN (лабораторне середовище).
- **RAW**: анти-спуфінг приватних джерел і захист DNS.
- **ICMP з WAN**: обмежений типами (PMTU та echo-reply з лімітом).
- **Bruteforce**: лише нові TCP-з'єднання (SYN без ACK) з WAN на
  адмін-порти; правила стоять після `established,related` та `invalid`,
  три стадії до динамічного blacklist, як у `hap-ac`.
- **Trunk/mDNS/`rosVersion`**: ті самі спільні механізми, що й у `hap-ac`.
- **VLAN**: створюється лише за наявності Guest, IoT або `trunkPort`.
  Якщо все вимкнено, LAN працює як плоский міст без VLAN. Перемикання
  режиму VLAN потребує застосування з `--reset`.
- **SSID**: у профілі немає Wi-Fi, тому приховані SSID не застосовуються.
- **WireGuard**: типово `wgEndpointMode="disabled"`.

## Параметри середовища

- `routerHost` — адреса CHR у VirtualBox (типово `192.168.10.1`).
- `routerUser` — користувач для SSH-підключення `setup.sh`.
- `poolLan`/`poolGuest`/`poolIot` — діапазони DHCP для трьох мереж.

## QoS Guest

`enableGuestLimit=true` разом із `enableGuest=true` створює
`/queue simple name=limit-guest` для `netGuest` з
`max-limit=10M/10M` (агрегатний ліміт + PCQ). У типовому профілі
`enableGuest=false`, тому ліміт неактивний. Зміна швидкості або
вимкнення — лише через `--reset`.

## Сумісність RouterOS

- `available-from` у `/ip service` з'явився в RouterOS 7.24; до того поле
  називалося `address`. Старий варіант виконується через `:execute`, щоб
  на 7.24+ не було deprecation warning.
- `/ip cloud` `ddns-enabled` на 7.24+ — enum `auto | yes` («вимкнено» =
  `auto` без Back To Home), до 7.24 — bool. Значення підставляється
  через `:execute`, щоб файл був синтаксично валідним для обох версій.

## Бекап

Автоматичного бекапу немає. Перед `--reset` зробіть резервну копію вручну.
