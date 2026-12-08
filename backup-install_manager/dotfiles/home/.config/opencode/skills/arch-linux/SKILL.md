---
name: Arch Linux
description: Адміністрування Arch Linux, systemd, pacman, Btrfs, Snapper та desktop-конфігурації.
---

# Arch Linux

- Спирайся на актуальні локальні конфігурації та офіційну документацію Arch Wiki.
- Не запускай pacman, systemctl із привілеями, mkinitcpio, grub-mkconfig чи зміну дисків без дозволу.
- Перед пакетними змінами перевіряй конфлікти, AUR походження та доступність пакетів.
- Для systemd перевіряй unit, drop-ins, залежності, enable/start окремо.
- Для Btrfs/Snapper уточнюй subvolume, mount options, timeline та cleanup policy.
- Не видаляй snapshots і не змінюй bootloader без підтвердженого плану відновлення.
- Після змін використовуй read-only перевірки статусу й журналів, де можливо.
