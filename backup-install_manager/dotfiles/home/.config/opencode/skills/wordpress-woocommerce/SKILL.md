---
name: Wordpress Woocommerce
description: Розробка WordPress/WooCommerce тем, PHP, Gutenberg, безпека, сумісність і локалізація.
---

# WordPress / WooCommerce

- Дотримуйся WordPress Coding Standards та WooCommerce API сумісності.
- Екрануй вивід (`esc_html`, `esc_attr`, `esc_url`), перевіряй nonce і capabilities.
- Для SQL використовуй `$wpdb->prepare`; для налаштувань — Settings API.
- Тексти обгортай у правильний text domain; підтримуй локалізацію.
- Не редагуй core, vendor або generated assets без прямої вимоги.
- Перевіряй WooCommerce template overrides на застарілі версії.
- Не імпортуй/експортуй дані та не запускай міграції на production без погодження.
