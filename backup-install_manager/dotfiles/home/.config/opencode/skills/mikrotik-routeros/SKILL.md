---
name: Mikrotik Routeros
description: MikroTik RouterOS, CHR, SSH, firewall, VLAN, WireGuard та безпечне керування парком.
---

# MikroTik RouterOS

- Визначай модель, RouterOS version, топологію, management path і доступний rollback.
- Перед змінами отримуй export/backup за погодженням; не виводь секрети.
- Спершу готуй read-only inventory і plan; відокремлюй plan від deploy.
- Не застосовуй конфігурацію до реального пристрою без явного підтвердження.
- Перевіряй firewall input/forward, NAT, маршрути, DHCP, VLAN, DNS та доступ керування.
- Використовуй Safe Mode/rollback там, де підтримується; не відрізай поточну SSH-сесію.
- Не вигадуй CLI-команди: звіряй синтаксис із версією RouterOS.
