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
APP_USER="${APP_USER:-www-data}"
BILL_DIR="${APP_DIR}/bill"
BACKEND_DIR="${APP_DIR}/backend"
FRONTEND_DIST="${APP_DIR}/frontend/dist"
BILL_SERVICE_NAME="${SERVICE_NAME}-bill"
BILL_SOCKET_PATH="/run/${BILL_SERVICE_NAME}/${BILL_SERVICE_NAME}.sock"
SOCKET_PATH="/run/${SERVICE_NAME}/${SERVICE_NAME}.sock"
BILL_VENV_DIR="${BILL_DIR}/.venv"
BILL_ENV_FILE="${BILL_DIR}/.env"
ENV_FILE="${BACKEND_DIR}/.env"
BILL_WORKERS="${BILL_WORKERS:-2}"
NGINX_SITE="/etc/nginx/sites-available/${SERVICE_NAME}"
CERT_FULL="/etc/letsencrypt/live/${DOMAIN}/fullchain.pem"
CERT_KEY="/etc/letsencrypt/live/${DOMAIN}/privkey.pem"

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
User=${APP_USER}
Group=${APP_USER}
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

chown -R "${APP_USER}:${APP_USER}" \
  "${BILL_DIR}/media" \
  "${BILL_DIR}/staticfiles" \
  "${BILL_DIR}/logs" 2>/dev/null || true
chown "${APP_USER}:${APP_USER}" "${BILL_DIR}/db.sqlite3" 2>/dev/null || true
chmod 664 "${BILL_DIR}/db.sqlite3" 2>/dev/null || true
chmod 775 "${BILL_DIR}"
chmod -R a+rX "${BILL_DIR}/frontend/dist"
chmod 640 "${BILL_ENV_FILE}"
chown root:"${APP_USER}" "${BILL_ENV_FILE}"
chmod 711 /root 2>/dev/null || true
chmod a+x "${APP_DIR}" "${BILL_DIR}" "${BILL_DIR}/frontend" "${BILL_DIR}/frontend/dist" 2>/dev/null || true

echo "==> Rewriting Nginx site (HTTP + HTTPS) with /bill/ routes"
# Full rewrite so Certbot HTTPS block cannot keep serving shop SPA for /bill/.
HAS_SSL=0
if [[ -f "${CERT_FULL}" && -f "${CERT_KEY}" ]]; then
  HAS_SSL=1
fi

COMMON_LOCATIONS=$(cat <<EOF
    client_max_body_size 25M;

    # --- billing ---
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
        rewrite ^/bill/?(.*)$ /\$1 break;
        proxy_pass http://${SERVICE_NAME}_bill_app;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 120s;
    }

    # --- shop ---
    location /api/store/chat/stream/ {
        proxy_pass http://${SERVICE_NAME}_app;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_buffering off;
        proxy_cache off;
        proxy_read_timeout 300s;
    }

    location /api/ {
        proxy_pass http://${SERVICE_NAME}_app;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 120s;
    }

    location /admin/ {
        proxy_pass http://${SERVICE_NAME}_app;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }

    location /static/ {
        alias ${BACKEND_DIR}/staticfiles/;
        expires 7d;
        add_header Cache-Control "public";
    }

    location /media/ {
        alias ${BACKEND_DIR}/media/;
        expires 7d;
        add_header Cache-Control "public";
    }

    location / {
        try_files \$uri \$uri/ /index.html;
    }
EOF
)

cp -a "${NGINX_SITE}" "${NGINX_SITE}.bak.$(date +%Y%m%d%H%M%S)" 2>/dev/null || true

if [[ "${HAS_SSL}" == "1" ]]; then
  cat > "${NGINX_SITE}" <<EOF
upstream ${SERVICE_NAME}_app {
    server unix:${SOCKET_PATH} fail_timeout=0;
}

upstream ${SERVICE_NAME}_bill_app {
    server unix:${BILL_SOCKET_PATH} fail_timeout=0;
}

server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN} www.${DOMAIN};
    return 301 https://\$host\$request_uri;
}

server {
    listen 443 ssl http2;
    listen [::]:443 ssl http2;
    server_name ${DOMAIN} www.${DOMAIN};

    ssl_certificate ${CERT_FULL};
    ssl_certificate_key ${CERT_KEY};
$( [[ -f /etc/letsencrypt/options-ssl-nginx.conf ]] && echo "    include /etc/letsencrypt/options-ssl-nginx.conf;" )
$( [[ -f /etc/letsencrypt/ssl-dhparams.pem ]] && echo "    ssl_dhparam /etc/letsencrypt/ssl-dhparams.pem;" )

    root ${FRONTEND_DIST};
    index index.html;

    access_log /var/log/nginx/${SERVICE_NAME}.access.log;
    error_log  /var/log/nginx/${SERVICE_NAME}.error.log;

${COMMON_LOCATIONS}
}
EOF
else
  cat > "${NGINX_SITE}" <<EOF
upstream ${SERVICE_NAME}_app {
    server unix:${SOCKET_PATH} fail_timeout=0;
}

upstream ${SERVICE_NAME}_bill_app {
    server unix:${BILL_SOCKET_PATH} fail_timeout=0;
}

server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN} www.${DOMAIN};

    root ${FRONTEND_DIST};
    index index.html;

    access_log /var/log/nginx/${SERVICE_NAME}.access.log;
    error_log  /var/log/nginx/${SERVICE_NAME}.error.log;

${COMMON_LOCATIONS}
}
EOF
fi

ln -sfn "${NGINX_SITE}" "/etc/nginx/sites-enabled/${SERVICE_NAME}"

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
echo "============================================"
echo "Checks:"
systemctl is-active "${BILL_SERVICE_NAME}" || true
grep -n 'location /bill' "${NGINX_SITE}" | head
curl -sI "https://${DOMAIN}/bill/" | head -n 8 || curl -sI "http://${DOMAIN}/bill/" | head -n 8 || true
