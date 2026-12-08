#!/usr/bin/env bash
# Full VPS refresh — pulls origin/main, rebuilds React, restarts Gunicorn+Nginx.
# Run as root:
#   cd /root/jordan && git fetch origin && git reset --hard origin/main && bash update.sh

set -euo pipefail

if [[ "$(uname -s)" == "Linux" ]] && grep -q $'\r' "$0" 2>/dev/null; then
  tmp="$(mktemp)"
  tr -d '\r' < "$0" > "$tmp"
  chmod +x "$tmp"
  exec bash "$tmp" "$@"
fi

APP_DIR="${APP_DIR:-/root/jordan}"
BACKEND_DIR="${APP_DIR}/backend"
FRONTEND_DIR="${APP_DIR}/frontend"
SERVICE_NAME="${SERVICE_NAME:-jordan}"
DOMAIN="${DOMAIN:-sejal.intvice.com}"
EXPECTED_REMOTE="https://github.com/searchgrand197/jordan.git"

cd "${APP_DIR}"

# deploy.sh may have chown'd the tree to www-data — that makes Git refuse root.
git config --global --add safe.directory "${APP_DIR}" 2>/dev/null || true
if [[ -d "${APP_DIR}/.git" ]]; then
  chown -R root:root "${APP_DIR}/.git" 2>/dev/null || true
fi

echo "==> Location: ${APP_DIR}"
echo "==> Remotes:"
git remote -v || true

# Ensure origin points at the correct repo
if ! git remote get-url origin 2>/dev/null | grep -q 'searchgrand197/jordan'; then
  echo "==> Fixing origin remote -> ${EXPECTED_REMOTE}"
  git remote remove origin 2>/dev/null || true
  git remote add origin "${EXPECTED_REMOTE}"
fi

echo "==> Fetch + hard reset to origin/main"
git fetch origin --prune
git checkout -B main origin/main
git reset --hard origin/main
# Keep runtime data; wipe stale build artifacts
git clean -fd \
  -e backend/.venv \
  -e backend/.env \
  -e backend/db.sqlite3 \
  -e backend/media \
  -e backend/staticfiles \
  -e backend/logs \
  -e frontend/node_modules \
  -e frontend/dist \
  -e bill/.venv \
  -e bill/.env \
  -e bill/db.sqlite3 \
  -e bill/media \
  -e bill/staticfiles \
  -e bill/logs \
  -e bill/frontend/node_modules \
  -e bill/frontend/dist \
  -e bill/message-sender/.baileys_auth

HEAD_SHA="$(git rev-parse --short HEAD)"
HEAD_MSG="$(git log -1 --pretty=%s)"
echo "==> Code is now: ${HEAD_SHA} — ${HEAD_MSG}"

if [[ ! -f "${BACKEND_DIR}/manage.py" ]]; then
  echo "ERROR: backend/manage.py missing in ${APP_DIR} — wrong folder?"
  exit 1
fi

echo "==> Python deps"
if [[ ! -d "${BACKEND_DIR}/.venv" ]]; then
  python3 -m venv "${BACKEND_DIR}/.venv"
fi
# shellcheck disable=SC1091
source "${BACKEND_DIR}/.venv/bin/activate"
pip install -q --upgrade pip wheel
pip install -q -r "${BACKEND_DIR}/requirements.txt"
pip install -q gunicorn

ENV_FILE="${BACKEND_DIR}/.env"
if [[ -f "${ENV_FILE}" ]]; then
  echo "==> Ensure production email / host settings in .env"
  ensure_env_line() {
    local key="$1"
    local value="$2"
    if ! grep -q "^${key}=" "${ENV_FILE}"; then
      printf '%s=%s\n' "${key}" "${value}" >> "${ENV_FILE}"
      echo "  added ${key}"
    fi
  }
  ensure_env_line EMAIL_BACKEND django.core.mail.backends.smtp.EmailBackend
  ensure_env_line EMAIL_HOST smtpout.secureserver.net
  ensure_env_line EMAIL_PORT 587
  ensure_env_line EMAIL_USE_TLS True
  ensure_env_line EMAIL_HOST_USER support@intvice.com
  # Password contains $ — keep single-quoted for bash/systemd.
  if ! grep -q "^EMAIL_HOST_PASSWORD=" "${ENV_FILE}"; then
    printf "%s\n" "EMAIL_HOST_PASSWORD='Nvn\$aroy001'" >> "${ENV_FILE}"
    echo "  added EMAIL_HOST_PASSWORD"
  fi
  if ! grep -q "^DEFAULT_FROM_EMAIL=" "${ENV_FILE}"; then
    printf "%s\n" "DEFAULT_FROM_EMAIL=\"Jordan Beauty Hub <support@intvice.com>\"" >> "${ENV_FILE}"
    echo "  added DEFAULT_FROM_EMAIL"
  fi
  ensure_env_line FRONTEND_URL "https://${DOMAIN}"
  ensure_env_line DJANGO_DEBUG False
fi

echo "==> Django migrate / static"
cd "${BACKEND_DIR}"
python manage.py migrate --noinput
mkdir -p media staticfiles logs
python manage.py collectstatic --noinput

SEED_DATA="${SEED_DATA:-1}"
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

echo "==> Rebuild frontend (required — nginx serves frontend/dist)"
cd "${FRONTEND_DIR}"
rm -rf dist
rm -rf node_modules/.vite 2>/dev/null || true
npm ci || npm install
npm run build

if [[ ! -f "${FRONTEND_DIR}/dist/index.html" ]]; then
  echo "ERROR: frontend/dist/index.html missing after build"
  exit 1
fi

ASSET_JS="$(grep -oE '/assets/[^"]+\.js' "${FRONTEND_DIR}/dist/index.html" | head -1 || true)"
echo "==> Built asset: ${ASSET_JS}"

BILL_DIR="${APP_DIR}/bill"
BILL_SERVICE_NAME="${SERVICE_NAME}-bill"
if [[ -f "${BILL_DIR}/manage.py" ]]; then
  echo "==> Update billing app (/bill/)"
  if [[ ! -d "${BILL_DIR}/.venv" ]]; then
    python3 -m venv "${BILL_DIR}/.venv"
  fi
  # shellcheck disable=SC1091
  source "${BILL_DIR}/.venv/bin/activate"
  pip install -q --upgrade pip wheel
  pip install -q -r "${BILL_DIR}/requirements.txt"
  pip install -q gunicorn
  cd "${BILL_DIR}"
  mkdir -p media staticfiles logs
  BILL_ENV_FILE="${BILL_DIR}/.env"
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
    ensure_bill_env() {
      local key="$1"
      local value="$2"
      if ! grep -q "^${key}=" "${BILL_ENV_FILE}"; then
        printf '%s=%s\n' "${key}" "${value}" >> "${BILL_ENV_FILE}"
        echo "  added ${key} to bill/.env"
      fi
    }
    # Force SQLite for this VPS layout (avoids leftover Postgres wholesale defaults).
    if grep -q '^USE_SQLITE=' "${BILL_ENV_FILE}"; then
      sed -i 's/^USE_SQLITE=.*/USE_SQLITE=true/' "${BILL_ENV_FILE}"
    else
      ensure_bill_env USE_SQLITE true
    fi
    ensure_bill_env WHATSAPP_AUTO_START False
    ensure_bill_env DEBUG False
  fi
  set -a
  # shellcheck disable=SC1090
  source "${BILL_ENV_FILE}"
  set +a
  export USE_SQLITE=true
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
    fi
  fi
  cd "${BILL_DIR}/frontend"
  rm -rf dist node_modules/.vite 2>/dev/null || true
  npm ci || npm install
  VITE_BASE=/bill/ VITE_API_URL=/bill/api npm run build
  # shellcheck disable=SC1091
  source "${BACKEND_DIR}/.venv/bin/activate"
fi

# Permissions so nginx (www-data) can read dist under /root
if [[ "${APP_DIR}" == /root/* ]]; then
  chmod 711 /root
  chmod -R a+rX "${FRONTEND_DIR}/dist" || true
  chmod a+x "${APP_DIR}" "${FRONTEND_DIR}" "${FRONTEND_DIR}/dist" 2>/dev/null || true
  if [[ -d "${BILL_DIR}/frontend/dist" ]]; then
    chmod -R a+rX "${BILL_DIR}/frontend/dist" || true
    chmod a+x "${BILL_DIR}" "${BILL_DIR}/frontend" "${BILL_DIR}/frontend/dist" 2>/dev/null || true
  fi
fi

cd "${APP_DIR}"
chown -R www-data:www-data \
  "${BACKEND_DIR}/media" \
  "${BACKEND_DIR}/staticfiles" \
  "${BACKEND_DIR}/logs" 2>/dev/null || true
# Gunicorn (www-data) must write SQLite and create -journal/-wal beside the DB.
chown www-data:www-data "${BACKEND_DIR}/db.sqlite3" 2>/dev/null || true
chmod 664 "${BACKEND_DIR}/db.sqlite3" 2>/dev/null || true
# Directory must be writable for SQLite temp files; also traversable for nginx.
chmod 775 "${BACKEND_DIR}" 2>/dev/null || true
if [[ -d "${BILL_DIR}" ]]; then
  chown -R www-data:www-data \
    "${BILL_DIR}/media" \
    "${BILL_DIR}/staticfiles" \
    "${BILL_DIR}/logs" 2>/dev/null || true
  chown www-data:www-data "${BILL_DIR}/db.sqlite3" 2>/dev/null || true
  chmod 664 "${BILL_DIR}/db.sqlite3" 2>/dev/null || true
  chmod 775 "${BILL_DIR}" 2>/dev/null || true
fi

# Ensure billing systemd unit + nginx /bill/ routes exist (update used to skip these).
if [[ -f "${BILL_DIR}/manage.py" ]]; then
  BILL_SOCKET_PATH="/run/${BILL_SERVICE_NAME}/${BILL_SERVICE_NAME}.sock"
  BILL_VENV_DIR="${BILL_DIR}/.venv"
  BILL_ENV_FILE="${BILL_DIR}/.env"
  BILL_WORKERS="${BILL_WORKERS:-2}"
  if [[ ! -f "/etc/systemd/system/${BILL_SERVICE_NAME}.service" ]]; then
    echo "==> Creating ${BILL_SERVICE_NAME} systemd unit"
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
    systemctl daemon-reload
    systemctl enable "${BILL_SERVICE_NAME}"
  fi

  NGINX_SITE="/etc/nginx/sites-available/${SERVICE_NAME}"
  if [[ -f "${NGINX_SITE}" ]] && ! grep -q 'location /bill/' "${NGINX_SITE}"; then
    echo "==> Adding /bill/ routes to Nginx"
    python3 - <<PY
from pathlib import Path
path = Path("${NGINX_SITE}")
text = path.read_text()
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
if "${SERVICE_NAME}_bill_app" not in text:
    # Insert upstream after the shop upstream block if possible
    marker = "upstream ${SERVICE_NAME}_app"
    idx = text.find(marker)
    if idx >= 0:
        end = text.find("}", idx)
        end = text.find("\n", end) + 1
        text = text[:end] + upstream + text[end:]
    else:
        text = upstream + text
if "location /bill/" not in text:
    # Prefer inserting before first location /api/ or location /
    for marker in ("    location /api/", "    location / {"):
        if marker in text:
            text = text.replace(marker, bill_locations + marker, 1)
            break
    else:
        text = text.replace("server {", "server {" + bill_locations, 1)
path.write_text(text)
print("Nginx /bill/ locations installed")
PY
  fi

  if [[ ! -f "${BILL_DIR}/frontend/dist/index.html" ]]; then
    echo "ERROR: ${BILL_DIR}/frontend/dist/index.html missing — billing UI was not built"
    exit 1
  fi
fi

echo "==> Restart jordan + billing + nginx"
systemctl daemon-reload
systemctl restart "${SERVICE_NAME}"
if systemctl cat "${BILL_SERVICE_NAME}" >/dev/null 2>&1; then
  systemctl enable "${BILL_SERVICE_NAME}" >/dev/null 2>&1 || true
  systemctl restart "${BILL_SERVICE_NAME}"
fi
nginx -t
systemctl reload nginx

sleep 2
if ! systemctl is-active --quiet "${SERVICE_NAME}"; then
  echo "ERROR: ${SERVICE_NAME} failed"
  journalctl -u "${SERVICE_NAME}" -n 40 --no-pager || true
  exit 1
fi
if systemctl cat "${BILL_SERVICE_NAME}" >/dev/null 2>&1 && ! systemctl is-active --quiet "${BILL_SERVICE_NAME}"; then
  echo "ERROR: ${BILL_SERVICE_NAME} failed"
  journalctl -u "${BILL_SERVICE_NAME}" -n 40 --no-pager || true
  exit 1
fi

echo
echo "============================================"
echo " Updated to ${HEAD_SHA}"
echo " Frontend: ${ASSET_JS}"
echo " Shop: https://${DOMAIN}"
echo " Bill: https://${DOMAIN}/bill/"
echo " Hard refresh: Ctrl+Shift+R"
echo "============================================"
echo "Verify from VPS:"
echo "  curl -s https://${DOMAIN}/ | head"
echo "  curl -sI https://${DOMAIN}/bill/ | head"
echo "  # JS name must match ${ASSET_JS}"
