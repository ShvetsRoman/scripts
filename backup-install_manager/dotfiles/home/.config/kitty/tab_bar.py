#!/usr/bin/env python3
# ============================================================
# Kitty — Custom Tab Titles
# Автоматичні Nerd Font іконки програм та назви папок.
#
# Kitty 0.51.1
# ============================================================

import os

# ------------------------------------------------------------
# Іконки програм
# ------------------------------------------------------------

APP_ICONS = {
    # Shell
    "zsh": "󰆍",
    "bash": "󱆃",
    "fish": "󰈺",
    "sh": "󰆍",

    # Editors
    "nvim": "",
    "vim": "",
    "vi": "",

    # System
    "btop": "󰍛",
    "htop": "󰄪",
    "top": "󰄪",

    # File managers
    "yazi": "󰇥",
    "ranger": "󰉋",
    "mc": "󰉋",
    "superfile": "󰉋",
    "spf": "󰉋",

    # Git
    "git": "󰊢",
    "lazygit": "󰊢",

    # Containers
    "docker": "󰡨",
    "podman": "󰡨",

    # Network
    "ssh": "󰣀",
    "curl": "󰖟",
    "wget": "󰖟",

    # Languages
    "python": "",
    "python3": "",
    "node": "",
    "npm": "",
    "go": "",
    "rustc": "",
    "cargo": "",

    # Utilities
    "fzf": "󰍉",
    "tmux": "",
    "less": "󰗚",
    "man": "󰗚",
}

# ------------------------------------------------------------
# Загальні іконки
# ------------------------------------------------------------

DEFAULT_APP_ICON = "󰘧"
FOLDER_ICON = "󰉋"

# ------------------------------------------------------------
# Визначення іконки програми
# ------------------------------------------------------------

def get_app_icon(executable: str) -> str:
    """Повертає Nerd Font іконку програми."""

    name = os.path.basename(executable or "").lower()

    return APP_ICONS.get(name, DEFAULT_APP_ICON)

# ------------------------------------------------------------
# Назва поточної папки
# ------------------------------------------------------------

def get_folder_name(path: str) -> str:
    """Повертає тільки назву останньої папки."""

    if not path:
        return "?"

    path = os.path.normpath(path)

    if path == "/":
        return "/"

    return os.path.basename(path)

# ------------------------------------------------------------
# Формування заголовка вкладки
# ------------------------------------------------------------

def draw_title(data: dict) -> str:
    """
    Формує заголовок вкладки.

    Використовує штатний TabAccessor Kitty:
      tab.active_exe — активна програма
      tab.active_wd  — робоча директорія

    """

    tab = data["tab"]

    index = data["index"]

    # executable = tab.active_exe or "unknown"
    # working_directory = tab.active_wd or ""
    executable = tab.active_oldest_exe or "unknown"
    working_directory = tab.active_oldest_wd or ""

    app_icon = get_app_icon(executable)
    folder_name = get_folder_name(working_directory)

    return (
        # f"󰆍 {index}: "
        f"{index}: "
        f"{app_icon} {executable} "
        f"{FOLDER_ICON} {folder_name}"
    )

