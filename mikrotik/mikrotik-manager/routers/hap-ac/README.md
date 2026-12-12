# Профіль hap-ac

Домашній MikroTik hAP ac (RB962UiGS-5HacT2HnT, MIPSBE, RouterOS 7.20+):
Wi-Fi, VLAN/trunk, WireGuard, гостьова та IoT-мережі.

## Wi-Fi

- `wifiDriver="legacy"` — `/interface wireless`; саме цей драйвер призначений
  для hAP ac.
- `wifiDriver="wifi-qcom-ac"` — `/interface wifi`, 802.11n/ac.
- `wifiDriver="wifi-qcom"` — `/interface wifi`, 802.11ax.
- Якщо обидва діапазони вимкнені, весь блок Wi-Fi пропускається; паролі
  Wi-Fi не обов'язкові.
- Guest/IoT створюються на кожному ввімкненому діапазоні:
  2.4 GHz — `wlan1-guest`/`wlan1-iot`, 5 GHz — `wlan2-guest`/`wlan2-iot`
  (для нового драйвера — `wifi-guest`/`wifi-guest5` тощо).
- SSID гостьової та IoT-мереж завжди приховані: legacy —
  `hide-ssid=yes`, нові драйвери — `configuration.hide-ssid=yes`.
- Ізоляція: legacy — `default-forwarding=no`, нові драйвери —
  `datapath.client-isolation=yes`.
- WPS вимикається через `wpsMode` (`wps-mode=$wpsMode`); помилка версії
  не зупиняє імпорт.
- Імена фізичних радіо для нового драйвера задаються
  `wifi2GhzInterface`/`wifi5GhzInterface`.

`wifi-qcom-ac` і `wifi-qcom` не призначені для MIPSBE-пристрою hAP ac;
сумісність навмисно не визначається автоматично.

## Trunk і VLAN

VLAN використовується лише тоді, коли ввімкнено Guest, IoT або задано
`trunkPort`. Якщо `enableGuest=false`, `enableIot=false` і `trunkPort=""`,
LAN працює як плоский міст: без `/interface vlan`, без bridge VLAN table
і з `vlan-filtering=no`. IP-адреса та DHCP LAN тоді прив'язані до мосту
`br-lan`.

- `lanPorts` (типово `ether2`–`ether4`) — access-порти VLAN 10 (у режимі VLAN).
- `trunkPort` (типово `ether5`) входить у bridge як
  `frame-types=admit-only-vlan-tagged` і додається до `tagged` VLAN 10/20/30.
- Access-порти отримують `pvid` і
  `frame-types=admit-only-untagged-and-priority-tagged`.
- Явний `untagged=` не використовується: RouterOS додає access-порти за `pvid`.
- `trunkPort` не може збігатися з `wanInterface` або елементом `lanPorts`;
  це перевіряють і `tools/validate-router.py`, і `config.rsc`.
- MAC Winbox і neighbor discovery прив'язані до access-портів (`LAN-L2`),
  тому в режимі VLAN через trunk керування йде за IP VLAN 10 (`vlan10-lan`).

Порожній `trunkPort=""` вимикає trunk. Якщо при цьому Guest та IoT вимкнені,
VLAN не використовується взагалі.

## mDNS

`enableMdns=true` вмикає `mdns-repeat-ifaces` для LAN та IoT (якщо IoT
увімкнений). Guest у повторювачі не бере участі. В INPUT додається дозвіл
UDP 5353 з IoT.

Властивість потребує RouterOS 7.16+. Блок обгорнутий у `:do/on-error`, тому
старіша версія лише пише попередження.

## QoS Guest

`enableGuestLimit=true` створює `/queue simple name=limit-guest` для
`netGuest` з `max-limit=guestLimitUpload/guestLimitDownload`. Швидкість
задається у форматі RouterOS (`512k`, `10M`, `1G`) і означає біти за секунду.

- Ліміт агрегатний на всю гостьову мережу; `PCQ` справедливо ділить смугу
  між клієнтами.
- Черга створюється лише при `enableGuest=true`; при вимкненому Guest
  параметр ігнорується.
- Профіль неідемпотентний: для зміни швидкості або вимкнення ліміту потрібен
  `setup.sh --reset`.

## WireGuard

`wgEndpointMode`:

- `ip` — endpoint `wgEndpointIp:wgPort`;
- `mikrotik-ddns` — домен із `/ip cloud print` і `wgPort`;
- `disabled` — WireGuard не створюється.

MikroTik Cloud DDNS не обходить CGNAT: для вхідного WireGuard через IPv4
потрібна публічна адреса або port forwarding. Back To Home для MIPSBE
недоступний.

`enableWgSsh`/`enableWgWinbox` відкривають відповідні служби з `wgNet`.
При `disabled` тумблери не діють.

## Порти адміністрування

`routerSshPort` — порт SSH-служби і порт підключення `setup.sh`;
`routerWinboxPort` — порт Winbox (типово 8291). Після зміни порту додайте
його до `bfPorts`, інакше bruteforce-захист лишиться на старому.

## Сумісність RouterOS

- `available-from` у `/ip service` з'явився в RouterOS 7.24; до того поле
  називалося `address` і тепер є застарілим.
- На 7.24+ застаріле ключове слово дає deprecation warning навіть у
  невиконуваній гілці, тому старий варіант виконується через `:execute`.
- `/ip cloud` `ddns-enabled` на 7.24+ — enum `auto | yes` («вимкнено» =
  `auto` без Back To Home), до 7.24 — bool; значення теж підставляється
  через `:execute`, щоб файл лишався синтаксично валідним для обох версій.

## Порядок застосування

Firewall, NAT і обмеження служб стоять **до** Wi-Fi та WAN-клієнта.
`/import` зупиняється на першій помилці, тому збій у пізнішому розділі
не повинен лишати роутер відкритим.

## Бекап

Автоматичного бекапу немає. Перед `--reset` зробіть резервну копію вручну.
