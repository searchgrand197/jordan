#!/usr/bin/env bash
# Wire Jordan Fashion Hub billing at /bill/ on an already-deployed shop.
# Run as root:
#   bash /root/jordan/ensure-bill.sh

set -euo pipefail

if [[ "$(uname -s)" == "Linux" ]] && grep -q $'\r' "$0" 2>/dev/null; then
  tmp="$(mktemp)"
  tr -d '\r' < "$0" > "$tmp"
  chmod +x "$tmp"
  exec bash "$tmp" "$@"
fi

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run as root: bash /root/jordan/ensure-bill.sh"
  exit 1
fi

APP_DIR="${APP_DIR:-/root/jordan}"
DOMAIN="${DOMAIN:-sejal.intvice.com}"
SERVICE_NAME="${SERVICE_NAME:-jordan}"
BILL_DIR="${APP_DIR}/bill"
BILL_SERVICE_NAME="${SERVICE_NAME}-bill"
BILL_SOCKET_PATH="/run/${BILL_SERVICE_NAME}/${BILL_SERVICE_NAME}.sock"
BILL_VENV_DIR="${BILL_DIR}/.venv"
BILL_ENV_FILE="${BILL_DIR}/.env"
BILL_WORKERS="${BILL_WORKERS:-2}"
NGINX_SITE="/etc/nginx/sites-available/${SERVICE_NAME}"

if [[ ! -f "${BILL_DIR}/manage.py" ]]; then
  echo "Missing ${BILL_DIR}/manage.py"
  exit 1
fi

echo "==> Ensuring bill/.env (SQLite)"
mkdir -p "${BILL_DIR}/media" "${BILL_DIR}/staticfiles" "${BILL_DIR}/logs"
if [[ ! -f "${BILL_ENV_FILE}" ]]; then
  BILL_SECRET="$(python3 -c 'import secrets; print(secrets.token_urlsafe(50))')"
  cat > "${BILL_ENV_FILE}" <<EOF
SECRET_KEY=${BILL_SECRET}
DEBUG=False
USE_SQLITE=true
ALLOWED_HOSTS=${DOMAIN},www.${DOMAIN},127.0.0.1,localhost
CORS_ALLOWED_ORIGINS=https://${DOMAIN},https://www.${DOMAIN}
OWNER_USERNAME=owner
OWNER_PASSWORD=Wholesale@2026
OWNER_EMAIL=owner@jordan.local
WHATSAPP_AUTO_START=False
EOF
fi
if grep -q '^USE_SQLITE=' "${BILL_ENV_FILE}"; then
  sed -i 's/^USE_SQLITE=.*/USE_SQLITE=true/' "${BILL_ENV_FILE}"
else
  echo 'USE_SQLITE=true' >> "${BILL_ENV_FILE}"
fi
grep -q '^WHATSAPP_AUTO_START=' "${BILL_ENV_FILE}" || echo 'WHATSAPP_AUTO_START=False' >> "${BILL_ENV_FILE}"

echo "==> Python venv + migrate"
if [[ ! -x "${BILL_VENV_DIR}/bin/python" ]]; then
  python3 -m venv "${BILL_VENV_DIR}"
fi
# shellcheck disable=SC1091
source "${BILL_VENV_DIR}/bin/activate"
pip install -q --upgrade pip wheel
pip install -q -r "${BILL_DIR}/requirements.txt"
pip install -q gunicorn
cd "${BILL_DIR}"
set -a
# shellcheck disable=SC1090
source "${BILL_ENV_FILE}"
set +a
export USE_SQLITE=true
python manage.py migrate --noinput
python manage.py collectstatic --noinput
ORG_COUNT="$(python - <<'PY'
import os, django
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
django.setup()
from accounts.models import Organization
print(Organization.objects.count())
PY
)"
if [[ "${ORG_COUNT}" == "0" ]]; then
  python manage.py seed_data || echo "WARN: seed_data failed"
fi

echo "==> Frontend build (/bill/)"
cd "${BILL_DIR}/frontend"
npm ci || npm install
VITE_BASE=/bill/ VITE_API_URL=/bill/api npm run build
if [[ ! -f "${BILL_DIR}/frontend/dist/index.html" ]]; then
  echo "Frontend build missing index.html"
  exit 1
fi

echo "==> systemd ${BILL_SERVICE_NAME}"
cat > "/etc/systemd/system/${BILL_SERVICE_NAME}.service" <<EOF
[Unit]
Description=Gunicorn for ${SERVICE_NAME} billing (${DOMAIN}/bill)
After=network.target

[Service]
User=www-data
Group=www-data
WorkingDirectory=${BILL_DIR}
EnvironmentFile=${BILL_ENV_FILE}
RuntimeDirectory=${BILL_SERVICE_NAME}
RuntimeDirectoryMode=0755
ExecStart=${BILL_VENV_DIR}/bin/gunicorn \\
  --workers ${BILL_WORKERS} \\
  --bind unix:${BILL_SOCKET_PATH} \\
  --access-logfile ${BILL_DIR}/logs/gunicorn-access.log \\
  --error-logfile ${BILL_DIR}/logs/gunicorn-error.log \\
  --timeout 120 \\
  config.wsgi:application
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

chown -R www-data:www-data \
  "${BILL_DIR}/media" \
  "${BILL_DIR}/staticfiles" \
  "${BILL_DIR}/logs" 2>/dev/null || true
chown www-data:www-data "${BILL_DIR}/db.sqlite3" 2>/dev/null || true
chmod 664 "${BILL_DIR}/db.sqlite3" 2>/dev/null || true
chmod 775 "${BILL_DIR}"
chmod -R a+rX "${BILL_DIR}/frontend/dist"
chmod 640 "${BILL_ENV_FILE}"
chown root:www-data "${BILL_ENV_FILE}"

echo "==> Nginx /bill/ routes"
if [[ ! -f "${NGINX_SITE}" ]]; then
  echo "Missing ${NGINX_SITE} — run bash /root/jordan/deploy.sh first"
  exit 1
fi

python3 - <<PY
from pathlib import Path
path = Path("${NGINX_SITE}")
text = path.read_text()
changed = False
upstream_name = "${SERVICE_NAME}_bill_app"
upstream = """
upstream ${SERVICE_NAME}_bill_app {
    server unix:${BILL_SOCKET_PATH} fail_timeout=0;
}
"""
bill_locations = """
    location = /bill {
        return 301 /bill/;
    }

    location /bill/media/ {
        alias ${BILL_DIR}/media/;
        expires 7d;
        add_header Cache-Control "public";
    }

    location /bill/static/ {
        alias ${BILL_DIR}/staticfiles/;
        expires 7d;
        add_header Cache-Control "public";
    }

    location /bill/ {
        rewrite ^/bill/?(.*)$ /$1 break;
        proxy_pass http://${SERVICE_NAME}_bill_app;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 120s;
    }

"""
if upstream_name not in text:
    marker = "upstream ${SERVICE_NAME}_app"
    idx = text.find(marker)
    if idx >= 0:
        end = text.find("}", idx)
        end = text.find("\\n", end) + 1
        text = text[:end] + upstream + text[end:]
    else:
        text = upstream + "\\n" + text
    changed = True
if "location /bill/" not in text:
    inserted = False
    for marker in ("    location /api/", "    location / {"):
        if marker in text:
            text = text.replace(marker, bill_locations + marker, 1)
            inserted = True
            break
    if not inserted:
        text = text.replace("server {", "server {" + bill_locations, 1)
    changed = True
if changed:
    path.write_text(text)
    print("Updated", path)
else:
    print("Nginx already has /bill/ routes")
PY

systemctl daemon-reload
systemctl enable "${BILL_SERVICE_NAME}"
systemctl restart "${BILL_SERVICE_NAME}"
nginx -t
systemctl reload nginx
sleep 2

if ! systemctl is-active --quiet "${BILL_SERVICE_NAME}"; then
  echo "ERROR: ${BILL_SERVICE_NAME} failed"
  journalctl -u "${BILL_SERVICE_NAME}" -n 50 --no-pager || true
  exit 1
fi

echo
echo "============================================"
echo " Billing is live"
echo " URL:   https://${DOMAIN}/bill/"
echo " Login: owner / Wholesale@2026"
echo " Status: systemctl status ${BILL_SERVICE_NAME}"
echo "============================================"
curl -sI "https://${DOMAIN}/bill/" | head -n 5 || true
