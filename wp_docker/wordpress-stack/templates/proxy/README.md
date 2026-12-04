# Центральний Traefik

Один proxy обслуговує всі Internet-сайти, підключені через `--central-proxy`.

```bash
make status
make logs
make restart
make healthcheck
```

Приклад підключення нового сайта з каталогу інсталятора:

```bash
./wordpress-stack.sh --mode internet --site blog --central-proxy
```

Перевірка після підключення:

```bash
cd ~/wp-proxy && make healthcheck
curl -I https://blog.example.com
```

- `make down` зупиняє proxy, тому всі сайти стають недоступними; для оновлення краще
  використовувати `make pull && make up` або `make restart`.
- `letsencrypt/acme.json` містить сертифікати; зберігайте його приватним і не видаляйте
  без потреби. Для переходу зі staging на production створіть окреме сховище.
- `.env.proxy` містить параметри proxy; не передавайте його іншим.
