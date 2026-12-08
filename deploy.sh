#!/usr/bin/env bash
# One-shot Ubuntu deploy: Django (Gunicorn) + Vite React build + Nginx
# Domain: sejal.intvice.com
# Target layout: /root/jordan/backend/manage.py
#
# On the VPS as root:
#   git clone https://github.com/searchgrand197/jordan.git /root/jordan
#   bash /root/jordan/deploy.sh
#
# Optional:
#   EMAIL=you@example.com bash /root/jordan/deploy.sh
#   SEED_DATA=0 bash /root/jordan/deploy.sh

set -euo pipefail

# Survive CRLF if the file was edited on Windows
if [[ "$(uname -s)" == "Linux" ]] && grep -q $'\r' "$0" 2>/dev/null; then
  tmp="$(mktemp)"
  tr -d '\r' < "$0" > "$tmp"
  exec bash "$tmp" "$@"
fi

# Drop stale env from other deploys that would override defaults
case "${DOMAIN:-}" in
  *yourbrand*|*real100*|agro*|*lab.intvice*) unset DOMAIN APP_NAME ;;
esac
case "${APP_NAME:-}" in
  yourbrand|real100agro|lab) unset APP_NAME ;;
esac

DOMAIN="${DOMAIN:-sejal.intvice.com}"
APP_NAME="${APP_NAME:-jordan}"
APP_USER="${APP_USER:-www-data}"
EMAIL="${EMAIL:-admin@${DOMAIN}}"
WORKERS="${WORKERS:-$(( $(nproc) * 2 + 1 ))}"
SEED_DATA="${SEED_DATA:-1}"
PREFERRED_APP_DIR="/root/jordan"
GIT_REMOTE="https://github.com/searchgrand197/jordan.git"

echo "==> Domain: ${DOMAIN}  (service: ${APP_NAME})"

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run as root: bash /root/jordan/deploy.sh"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Prefer /root/jordan, else detect from script / cwd (repo root has backend/manage.py)
find_app_dir() {
  local candidate="$1"
  [[ -f "${candidate}/backend/manage.py" ]]
}

if [[ -n "${APP_DIR:-}" ]]; then
  :
elif find_app_dir "${PREFERRED_APP_DIR}" && { [[ "${SCRIPT_DIR}" == "${PREFERRED_APP_DIR}" ]] || [[ "${SCRIPT_DIR}" == "/root/jordan" ]]; }; then
  APP_DIR="${PREFERRED_APP_DIR}"
elif find_app_dir "${SCRIPT_DIR}"; then
  APP_DIR="${SCRIPT_DIR}"
elif find_app_dir "$(pwd)"; then
  APP_DIR="$(pwd)"
elif find_app_dir "${PREFERRED_APP_DIR}"; then
  APP_DIR="${PREFERRED_APP_DIR}"
else
  echo "Could not find backend/manage.py."
  echo "Expected: /root/jordan/backend/manage.py"
  echo "  git clone ${GIT_REMOTE} /root/jordan"
  echo "  bash /root/jordan/deploy.sh"
  exit 1
fi

APP_DIR="$(cd "${APP_DIR}" && pwd)"
BACKEND_DIR="${APP_DIR}/backend"
FRONTEND_DIR="${APP_DIR}/frontend"
FRONTEND_DIST="${FRONTEND_DIR}/dist"
VENV_DIR="${BACKEND_DIR}/.venv"
ENV_FILE="${BACKEND_DIR}/.env"
SOCKET_PATH="/run/${APP_NAME}/${APP_NAME}.sock"
SERVICE_NAME="${APP_NAME}"
NGINX_SITE="/etc/nginx/sites-available/${APP_NAME}"

BILL_DIR="${APP_DIR}/bill"
BILL_FRONTEND_DIR="${BILL_DIR}/frontend"
BILL_FRONTEND_DIST="${BILL_FRONTEND_DIR}/dist"
BILL_VENV_DIR="${BILL_DIR}/.venv"
BILL_ENV_FILE="${BILL_DIR}/.env"
BILL_SERVICE_NAME="${APP_NAME}-bill"
BILL_SOCKET_PATH="/run/${BILL_SERVICE_NAME}/${BILL_SERVICE_NAME}.sock"
BILL_WORKERS="${BILL_WORKERS:-2}"

echo "==> App directory: ${APP_DIR}"
echo "==> Backend:       ${BACKEND_DIR}"
echo "==> Billing app:   ${BILL_DIR}  (/bill/)"

# /root is mode 700 by default — Nginx/www-data needs traverse
if [[ "${APP_DIR}" == /root/* ]]; then
  echo "==> Allowing Nginx/Gunicorn to traverse /root -> jordan"
  chmod 711 /root
  chmod 755 /root/jordan 2>/dev/null || true
  d="${APP_DIR}"
  while [[ "${d}" == /root/* && "${d}" != "/root" ]]; do
    chmod a+x "${d}" 2>/dev/null || true
    d="$(dirname "${d}")"
  done
fi

if [[ ! -f "${BACKEND_DIR}/manage.py" ]]; then
  echo "manage.py not found in ${BACKEND_DIR}"
  exit 1
fi

if [[ ! -f "${BACKEND_DIR}/requirements.txt" ]]; then
  echo "requirements.txt not found in ${BACKEND_DIR}"
  exit 1
fi

if [[ ! -f "${FRONTEND_DIR}/package.json" ]]; then
  echo "Frontend not found at ${FRONTEND_DIR}"
  echo "Expected: frontend/package.json (Vite React SPA)"
  exit 1
fi

id -u "${APP_USER}" >/dev/null 2>&1 || APP_USER="www-data"

echo "==> Installing system packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y \
  python3 python3-venv python3-pip python3-dev \
  build-essential libsqlite3-dev \
  nginx curl ca-certificates gnupg \
  certbot python3-certbot-nginx \
  git

# Node.js 20 LTS for Vite build
if ! command -v node >/dev/null 2>&1 || [[ "$(node -v 2>/dev/null | sed 's/v//' | cut -d. -f1)" -lt 18 ]]; then
  echo "==> Installing Node.js 20"
  curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
  apt-get install -y nodejs
fi

echo "==> Creating Python venv + installing deps"
python3 -m venv "${VENV_DIR}"
# shellcheck disable=SC1091
source "${VENV_DIR}/bin/activate"
pip install --upgrade pip wheel
pip install -r "${BACKEND_DIR}/requirements.txt"
pip install gunicorn

if [[ ! -f "${ENV_FILE}" ]]; then
  SECRET="$(python3 -c 'import secrets; print(secrets.token_urlsafe(50))')"
  cat > "${ENV_FILE}" <<EOF
DJANGO_SECRET_KEY=${SECRET}
DJANGO_DEBUG=False
DJANGO_ALLOWED_HOSTS=${DOMAIN},www.${DOMAIN},127.0.0.1,localhost
DJANGO_TIME_ZONE=Asia/Kolkata
DJANGO_LOG_LEVEL=INFO
SQLITE_PATH=db.sqlite3
CORS_ALLOWED_ORIGINS=https://${DOMAIN},https://www.${DOMAIN}
CSRF_TRUSTED_ORIGINS=https://${DOMAIN},https://www.${DOMAIN},http://${DOMAIN},http://www.${DOMAIN}
FRONTEND_URL=https://${DOMAIN}
FRONTEND_DIST=${FRONTEND_DIST}
SHIPPING_FLAT_FEE=0.00
FREE_SHIPPING_THRESHOLD=0.00
MAX_CART_ITEM_QUANTITY=999
STORE_WHATSAPP_NUMBER=
EMAIL_BACKEND=django.core.mail.backends.smtp.EmailBackend
EMAIL_HOST=smtpout.secureserver.net
EMAIL_PORT=587
EMAIL_USE_TLS=True
EMAIL_HOST_USER=support@intvice.com
EMAIL_HOST_PASSWORD='Nvn\$aroy001'
DEFAULT_FROM_EMAIL="Jordan Beauty Hub <support@intvice.com>"
GOOGLE_GEMINI_API_KEY=
GEMINI_MODEL=gemini-3.5-flash-lite
ALLOW_DEMO_AUTH=0
DJANGO_SECURE_SSL_REDIRECT=True
DJANGO_SECURE_HSTS_SECONDS=31536000
EOF
  echo "==> Wrote ${ENV_FILE}"
else
  echo "==> Using existing ${ENV_FILE}"
fi

mkdir -p "${BACKEND_DIR}/media" "${BACKEND_DIR}/staticfiles" "${BACKEND_DIR}/logs"

set -a
# shellcheck disable=SC1090
source "${ENV_FILE}"
set +a

echo "==> Building React frontend (Vite)"
cd "${FRONTEND_DIR}"
# Vite 8 / Rolldown needs platform optional deps (@rolldown/binding-linux-x64-gnu).
# Never use --omit=optional. Clean install avoids Windows lockfile optional-dep bugs.
rm -rf node_modules
if ! npm ci; then
  echo "==> npm ci failed — refreshing lock + install"
  rm -rf node_modules package-lock.json
  npm install
fi
if ! npm run build; then
  echo "==> Build failed — reinstalling deps (Rolldown native binding fix)"
  rm -rf node_modules package-lock.json
  npm install
  npm run build
fi
if [[ ! -f "${FRONTEND_DIST}/index.html" ]]; then
  echo "Frontend build failed — missing ${FRONTEND_DIST}/index.html"
  exit 1
fi

echo "==> Django migrate + collectstatic"
cd "${BACKEND_DIR}"
python manage.py migrate --noinput
python manage.py collectstatic --noinput

if [[ "${SEED_DATA}" == "1" ]]; then
  PRODUCT_COUNT="$(python - <<'PY'
import os, django
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
django.setup()
from apps.catalog.models import Product
print(Product.objects.count())
PY
)"
  if [[ "${PRODUCT_COUNT}" == "0" ]]; then
    echo "==> Seeding sample categories, products, looks and coupon"
    python manage.py seed_catalog --force || echo "WARN: seed_catalog failed (continuing)"
    echo "==> Attaching sample product / category photos"
    python manage.py attach_sample_images --force || echo "WARN: attach_sample_images failed (continuing)"
  else
    echo "==> DB already has ${PRODUCT_COUNT} products — skip seed"
  fi
fi

# ---------------------------------------------------------------------------
# Jordan Fashion Hub billing (Smart Ledger) at /bill/
# ---------------------------------------------------------------------------
if [[ -f "${BILL_DIR}/manage.py" ]]; then
  echo "==> Deploying billing app (Jordan Fashion Hub) at /bill/"
  python3 -m venv "${BILL_VENV_DIR}"
  # shellcheck disable=SC1091
  source "${BILL_VENV_DIR}/bin/activate"
  pip install --upgrade pip wheel
  pip install -r "${BILL_DIR}/requirements.txt"
  pip install gunicorn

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
    echo "==> Wrote ${BILL_ENV_FILE}"
  else
    echo "==> Using existing ${BILL_ENV_FILE}"
  fi

  mkdir -p "${BILL_DIR}/media" "${BILL_DIR}/staticfiles" "${BILL_DIR}/logs"

  echo "==> Building billing frontend (base /bill/)"
  cd "${BILL_FRONTEND_DIR}"
  rm -rf node_modules
  if ! npm ci; then
    rm -rf node_modules package-lock.json
    npm install
  fi
  VITE_BASE=/bill/ VITE_API_URL=/bill/api npm run build
  if [[ ! -f "${BILL_FRONTEND_DIST}/index.html" ]]; then
    echo "Billing frontend build failed — missing ${BILL_FRONTEND_DIST}/index.html"
    exit 1
  fi

  echo "==> Billing migrate + collectstatic + seed"
  cd "${BILL_DIR}"
  set -a
  # shellcheck disable=SC1090
  source "${BILL_ENV_FILE}"
  set +a
  python manage.py migrate --noinput
  python manage.py collectstatic --noinput
  if [[ "${SEED_DATA}" == "1" ]]; then
    ORG_COUNT="$(python - <<'PY'
import os, django
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
django.setup()
from accounts.models import Organization
print(Organization.objects.count())
PY
)"
    if [[ "${ORG_COUNT}" == "0" ]]; then
      python manage.py seed_data || echo "WARN: bill seed_data failed (continuing)"
    else
      echo "==> Billing DB already has ${ORG_COUNT} organization(s) — skip seed"
    fi
  fi

  # Re-activate shop venv for any later shop commands
  # shellcheck disable=SC1091
  source "${VENV_DIR}/bin/activate"
else
  echo "==> No bill/ app found — skipping /bill/ deploy"
fi

echo "==> Fixing ownership for ${APP_USER}"
# Keep .git owned by root so future git pull/update.sh works as root.
chown -R root:root "${APP_DIR}/.git" 2>/dev/null || true
git config --global --add safe.directory "${APP_DIR}" 2>/dev/null || true
chown -R "${APP_USER}:${APP_USER}" \
  "${BACKEND_DIR}/media" \
  "${BACKEND_DIR}/staticfiles" \
  "${BACKEND_DIR}/logs" \
  "${BACKEND_DIR}/.venv" \
  "${FRONTEND_DIST}" 2>/dev/null || true
# App code readable by service user; writable DB/media.
chown -R "${APP_USER}:${APP_USER}" "${APP_DIR}"
chown -R root:root "${APP_DIR}/.git" 2>/dev/null || true
chmod 640 "${ENV_FILE}"
chown root:"${APP_USER}" "${ENV_FILE}"
chmod 775 "${BACKEND_DIR}"
chmod 664 "${BACKEND_DIR}/db.sqlite3" 2>/dev/null || true
chown "${APP_USER}:${APP_USER}" "${BACKEND_DIR}/db.sqlite3" 2>/dev/null || true
# Allow nginx to read frontend build under /root
chmod 711 /root 2>/dev/null || true
chmod -R a+rX "${FRONTEND_DIST}" 2>/dev/null || true
chmod a+x "${APP_DIR}" "${FRONTEND_DIR}" "${FRONTEND_DIST}" 2>/dev/null || true
if [[ -d "${BILL_DIR}" ]]; then
  chmod 640 "${BILL_ENV_FILE}" 2>/dev/null || true
  chown root:"${APP_USER}" "${BILL_ENV_FILE}" 2>/dev/null || true
  chmod 775 "${BILL_DIR}"
  chmod 664 "${BILL_DIR}/db.sqlite3" 2>/dev/null || true
  chown "${APP_USER}:${APP_USER}" "${BILL_DIR}/db.sqlite3" 2>/dev/null || true
  chmod -R a+rX "${BILL_FRONTEND_DIST}" 2>/dev/null || true
  chmod a+x "${BILL_DIR}" "${BILL_FRONTEND_DIR}" "${BILL_FRONTEND_DIST}" 2>/dev/null || true
fi

echo "==> Writing Gunicorn systemd unit (shop)"
cat > "/etc/systemd/system/${SERVICE_NAME}.service" <<EOF
[Unit]
Description=Gunicorn for ${APP_NAME} (${DOMAIN})
After=network.target

[Service]
User=${APP_USER}
Group=${APP_USER}
WorkingDirectory=${BACKEND_DIR}
EnvironmentFile=${ENV_FILE}
RuntimeDirectory=${APP_NAME}
RuntimeDirectoryMode=0755
ExecStart=${VENV_DIR}/bin/gunicorn \\
  --workers ${WORKERS} \\
  --bind unix:${SOCKET_PATH} \\
  --access-logfile ${BACKEND_DIR}/logs/gunicorn-access.log \\
  --error-logfile ${BACKEND_DIR}/logs/gunicorn-error.log \\
  --timeout 120 \\
  config.wsgi:application
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

if [[ -f "${BILL_DIR}/manage.py" ]]; then
  echo "==> Writing Gunicorn systemd unit (billing /bill/)"
  cat > "/etc/systemd/system/${BILL_SERVICE_NAME}.service" <<EOF
[Unit]
Description=Gunicorn for ${APP_NAME} billing (${DOMAIN}/bill)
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
fi

echo "==> Writing Nginx site for ${DOMAIN}"
cat > "${NGINX_SITE}" <<EOF
upstream ${APP_NAME}_app {
    server unix:${SOCKET_PATH} fail_timeout=0;
}

upstream ${APP_NAME}_bill_app {
    server unix:${BILL_SOCKET_PATH} fail_timeout=0;
}

server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN} www.${DOMAIN};

    client_max_body_size 25M;

    root ${FRONTEND_DIST};
    index index.html;

    access_log /var/log/nginx/${APP_NAME}.access.log;
    error_log  /var/log/nginx/${APP_NAME}.error.log;

    # --- Jordan Fashion Hub billing at /bill/ ---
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
        proxy_pass http://${APP_NAME}_bill_app;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 120s;
    }

    location /api/store/chat/stream/ {
        proxy_pass http://${APP_NAME}_app;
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
        proxy_pass http://${APP_NAME}_app;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 120s;
    }

    location /admin/ {
        proxy_pass http://${APP_NAME}_app;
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
}
EOF

ln -sfn "${NGINX_SITE}" "/etc/nginx/sites-enabled/${APP_NAME}"

if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
  echo "==> Opening firewall for Nginx"
  ufw allow OpenSSH || true
  ufw allow 'Nginx Full' || true
fi

echo "==> Starting services"
systemctl daemon-reload
systemctl enable "${SERVICE_NAME}"
systemctl restart "${SERVICE_NAME}"
if [[ -f "/etc/systemd/system/${BILL_SERVICE_NAME}.service" ]]; then
  systemctl enable "${BILL_SERVICE_NAME}"
  systemctl restart "${BILL_SERVICE_NAME}"
fi
sleep 2

if ! systemctl is-active --quiet "${SERVICE_NAME}"; then
  echo "ERROR: ${SERVICE_NAME} failed to start"
  journalctl -u "${SERVICE_NAME}" -n 40 --no-pager || true
  exit 1
fi
if [[ -f "/etc/systemd/system/${BILL_SERVICE_NAME}.service" ]] && ! systemctl is-active --quiet "${BILL_SERVICE_NAME}"; then
  echo "ERROR: ${BILL_SERVICE_NAME} failed to start"
  journalctl -u "${BILL_SERVICE_NAME}" -n 40 --no-pager || true
  exit 1
fi

nginx -t
systemctl reload nginx

echo "==> Attempting Let's Encrypt SSL (DNS A record for ${DOMAIN} must point here)"
# Only request certs for hostnames that resolve (www often has no DNS yet).
CERTBOT_DOMAINS=(-d "${DOMAIN}")
if getent hosts "www.${DOMAIN}" >/dev/null 2>&1 || host "www.${DOMAIN}" >/dev/null 2>&1; then
  CERTBOT_DOMAINS+=(-d "www.${DOMAIN}")
else
  echo "==> Skipping www.${DOMAIN} (no DNS A/AAAA record)"
fi
if certbot --nginx \
    "${CERTBOT_DOMAINS[@]}" \
    --expand \
    --non-interactive --agree-tos -m "${EMAIL}" --redirect; then
  echo "SSL enabled: https://${DOMAIN}"
else
  echo "WARN: Certbot failed (DNS not ready yet?). Site is on http://${DOMAIN}"
  echo "Later run:"
  echo "  certbot --nginx -d ${DOMAIN} -m ${EMAIL} --agree-tos --non-interactive --redirect"
fi

systemctl restart "${SERVICE_NAME}"
if [[ -f "/etc/systemd/system/${BILL_SERVICE_NAME}.service" ]]; then
  systemctl restart "${BILL_SERVICE_NAME}"
fi
systemctl reload nginx

echo
echo "============================================"
echo " Deploy complete"
echo " Shop:    https://${DOMAIN}"
echo " Billing: https://${DOMAIN}/bill/"
echo " API:     /api/"
echo " Django:  /admin/"
echo " App:     ${APP_DIR}"
echo " Backend: ${BACKEND_DIR}"
echo " Bill:    ${BILL_DIR}"
echo " Env:     ${ENV_FILE}"
echo " Bill env:${BILL_ENV_FILE}"
echo " Logs:    ${BACKEND_DIR}/logs/"
echo " Status:  systemctl status ${SERVICE_NAME}"
echo " Bill:    systemctl status ${BILL_SERVICE_NAME}"
echo " Login:   owner / Wholesale@2026  (change in ${BILL_ENV_FILE})"
echo "============================================"
echo "Install path: /root/jordan/backend/manage.py"
echo "Clone + deploy:"
echo "  git clone ${GIT_REMOTE} /root/jordan"
echo "  bash /root/jordan/deploy.sh"
echo "Refresh later:"
echo "  bash /root/jordan/update.sh"
echo "Fill secrets in ${ENV_FILE}, then: systemctl restart ${SERVICE_NAME}"
