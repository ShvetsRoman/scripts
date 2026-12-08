---
name: Ansible Automation
description: Ansible inventory, playbooks, roles, idempotency, check mode та безпечний deploy.
---

# Ansible

- Перевіряй inventory, групові змінні, SSH transport, become та host key policy.
- Не зберігай паролі/ключі у plaintext; використовуй Ansible Vault або зовнішній secret store.
- Віддавай перевагу декларативним ідемпотентним модулям над shell/command.
- Починай із `--syntax-check`, `--list-hosts`, `--check` і `--diff`, коли доречно.
- Не запускай deploy без явного погодження цільових хостів і змін.
- Обмежуй паралельність для критичних систем; передбачай serial і rollback.
