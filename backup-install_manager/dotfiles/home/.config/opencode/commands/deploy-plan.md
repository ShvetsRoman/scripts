---
description: Скласти перевірений план розгортання та відкату без його виконання
agent: orchestrator
---
Підготуй deployment plan для: $ARGUMENTS

Завантаж релевантні Skills. Досліди інфраструктуру, середовище, залежності та наявні процедури. За потреби делегуй `explore`, `reviewer` або `security-auditor` read-only. Сформуй preflight, backup, конфігураційні перевірки, послідовність кроків, health checks, критерії зупинки та rollback. Вкажи всі команди лише як план, позначаючи потенційно руйнівні. Не виконуй deploy, restart, migration, firewall/network changes чи команди з привілеями.
