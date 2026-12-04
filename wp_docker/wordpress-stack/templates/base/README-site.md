# Інструкція до встановленого WordPress-сайта

## Перший запуск

```bash
make up
make healthcheck
make wp CMD="option get siteurl"
```

Після `make up` відкрийте `SITE_URL` із `.env`. Якщо сайт не відповідає, спершу перегляньте
`make status` і `make logs`.

## Щоденні команди

- `make up` — запустити сервіси й дочекатися готовності healthcheck.
- `make down` — зупинити сервіси, не видаляючи дані.
- `make status` — показати стан контейнерів.
- `make logs` — переглядати логи сервісів.
- `make wp CMD="plugin list"` — виконати команду WP-CLI.
- `make backup` — створити приватний архів бази даних і, за замовчуванням, файлів `data/wordpress` у `backups/`.
- `make restore BACKUP=назва.tar.gz` — підтвердити й відновити базу та файли з повної копії (або `.sql.gz` — лише базу).
- `make healthcheck` — перевірити HTTP і статуси контейнерів.

## Безпека та резервні копії

```bash
# Повна копія: база + .env + файли WordPress.
make backup

# Відновлення з підтвердженням.
make restore BACKUP=wp-blog-full-20260101-030000-000000000.tar.gz
```

Файл `.env` містить паролі; не передавайте його іншим і не додавайте до системи контролю версій. Для копії лише бази встановіть `BACKUP_INCLUDE_FILES=false`. Копіюйте резервні копії на інший пристрій.
