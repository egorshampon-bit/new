#!/usr/bin/env bash
set -euo pipefail

APP_DIR="/opt/tg_autoposter"
REPO_URL="https://github.com/egorshampon-bit/new.git"
SERVICE_NAME="tg_autoposter"

echo "=== Установка Telegram Autoposter Bot на VPS ==="

if [ "$(id -u)" -ne 0 ]; then
  echo "Запустите скрипт от имени root (sudo bash install_vps.sh)"
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y git python3 python3-venv python3-pip

if [ -d "$APP_DIR/.git" ]; then
  echo "Обновление существующего репозитория в $APP_DIR..."
  git -C "$APP_DIR" pull --ff-only origin main
else
  echo "Клонирование репозитория в $APP_DIR..."
  rm -rf "$APP_DIR"
  git clone --branch main "$REPO_URL" "$APP_DIR"
fi

cd "$APP_DIR"

if [ ! -d ".venv" ]; then
  python3 -m venv .venv
fi

.venv/bin/pip install --upgrade pip
.venv/bin/pip install --no-cache-dir -r requirements.txt

mkdir -p "$APP_DIR/data"

if [ ! -f "$APP_DIR/.env" ]; then
  BOT_TOKEN="${TELEGRAM_BOT_TOKEN:-}"
  if [ -z "$BOT_TOKEN" ]; then
    read -r -p "Введите TELEGRAM_BOT_TOKEN: " BOT_TOKEN
  fi
  TZ_VAL="${TIMEZONE:-Europe/Moscow}"
  PASS_VAL="${ADMIN_PASSWORD:-2319}"

  cat > "$APP_DIR/.env" <<EOF
TELEGRAM_BOT_TOKEN=${BOT_TOKEN}
TIMEZONE=${TZ_VAL}
DB_PATH=${APP_DIR}/data/bot.sqlite
POLL_INTERVAL_SECONDS=15
ADMIN_IDS=
ADMIN_PASSWORD=${PASS_VAL}
EOF
  chmod 600 "$APP_DIR/.env"
fi

.venv/bin/python bot.py --check

cat > "/etc/systemd/system/${SERVICE_NAME}.service" <<EOF
[Unit]
Description=Telegram Autoposter Bot
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=${APP_DIR}
ExecStart=${APP_DIR}/.venv/bin/python ${APP_DIR}/bot.py
Restart=always
RestartSec=5
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable "${SERVICE_NAME}"
systemctl restart "${SERVICE_NAME}"

echo ""
echo "✓ Готово! Статус сервиса:"
systemctl --no-pager -l status "${SERVICE_NAME}" | head -n 15
echo ""
echo "Логи в реальном времени: journalctl -u ${SERVICE_NAME} -f"
