---
name: Docker Management
description: Docker Engine, Compose, образи, мережі, volumes, безпечне обслуговування контейнерів.
---

# Docker

- Спершу оглянь compose-файли, Dockerfile, labels, volumes, networks та healthchecks.
- Ніколи не виконуй `docker compose down -v`, `docker volume prune`, `docker system prune`
  або видалення образів без явного погодження та оцінки втрати даних.
- Не публікуй порти без потреби; не запускай контейнери privileged без обґрунтування.
- Не вбудовуй секрети в образи, build args чи репозиторій.
- Для оновлення зафіксуй тег/digest, перевір сумісність і план rollback.
- Перевіряй health, логи та фактичні mounts; не вважай `running` доказом працездатності.
