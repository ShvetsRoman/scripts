# Керування центральним Traefik (спільний proxy для кількох сайтів).
# down зупиняє proxy для всіх сайтів; restart безпечніший під час оновлення.
SHELL := /bin/bash
COMPOSE := docker compose --env-file .env.proxy -f compose.proxy.yml

.PHONY: help config up down restart status logs healthcheck pull

help: ## Показати доступні команди
	@awk 'BEGIN {FS = ":.*## "; print "Команди:"} /^[a-zA-Z0-9_-]+:.*## / {printf "  %-16s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

config: ## Перевірити конфігурацію Compose
	$(COMPOSE) config --quiet

up: ## Запустити proxy
	$(COMPOSE) up -d --remove-orphans --wait --wait-timeout 180

down: ## Зупинити proxy (сайти стануть недоступними)
	$(COMPOSE) down

restart: ## Перезапустити proxy без зупинки сайтів
	$(COMPOSE) restart

status: ## Показати стан proxy
	$(COMPOSE) ps

logs: ## Переглядати логи Traefik
	$(COMPOSE) logs -f --tail=100 traefik

healthcheck: ## Перевірити Traefik ping
	$(COMPOSE) exec traefik traefik healthcheck --ping

pull: ## Завантажити новий образ Traefik
	$(COMPOSE) pull
