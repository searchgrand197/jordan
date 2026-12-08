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

ensure_env_line() {
  local key="$1"
  local value="$2"
  if grep -q "^${key}=" "${BILL_ENV_FILE}"; then
    sed -i "s|^${key}=.*|${key}=${value}|" "${BILL_ENV_FILE}"
  else
    echo "${key}=${value}" >> "${BILL_ENV_FILE}"
  fi
}

ensure_env_line USE_SQLITE true
ensure_env_line WHATSAPP_AUTO_START False
ensure_env_line WHATSAPP_ENABLED False
ensure_env_line OWNER_USERNAME owner
ensure_env_line OWNER_PASSWORD 'Wholesale@2026'
ensure_env_line OWNER_EMAIL owner@jordan.local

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

echo "==> Ensuring owner login (owner / Wholesale@2026)"
python - <<'PY'
import os
import django

os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
django.setup()

from django.conf import settings
from django.contrib.auth import get_user_model
from accounts.models import Organization, UserProfile

User = get_user_model()
username = getattr(settings, "OWNER_USERNAME", "owner")
password = getattr(settings, "OWNER_PASSWORD", "Wholesale@2026")
email = getattr(settings, "OWNER_EMAIL", "owner@jordan.local")

user, created = User.objects.get_or_create(
    username=username,
    defaults={
        "email": email,
        "is_staff": True,
        "is_superuser": True,
        "is_active": True,
    },
)
changed = created
if not user.is_active or not user.is_staff or not user.is_superuser:
    user.is_active = True
    user.is_staff = True
    user.is_superuser = True
    changed = True
if email and user.email != email:
    user.email = email
    changed = True
if created or not user.check_password(password):
    user.set_password(password)
    changed = True
if changed:
    user.save()

org, _ = Organization.objects.get_or_create(
    slug="default",
    defaults={"name": "Jordan Fashion Hub"},
)
profile, _ = UserProfile.objects.get_or_create(
    user=user,
    defaults={"organization": org, "role": UserProfile.ROLE_OWNER},
)
if profile.organization_id != org.id or profile.role != UserProfile.ROLE_OWNER:
    profile.organization = org
    profile.role = UserProfile.ROLE_OWNER
    profile.save(update_fields=["organization", "role"])

print(f"owner_ready username={user.username} active={user.is_active} created={created}")
PY

# Replace plumbing leftover catalogs with beauty products; seed if empty.
NEED_BEAUTY_SEED="$(python - <<'PY'
import os, django
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
django.setup()
from products.models import Product
from django.db.models import Q
count = Product.objects.count()
plumbing = Product.objects.filter(
    Q(name__icontains="Ball Valve")
    | Q(name__icontains="CPVC")
    | Q(name__icontains="Plumbing")
    | Q(category__name__icontains="Pipes")
).exists()
if count == 0 or plumbing:
    print("reset")
else:
    print("ok")
PY
)"
if [[ "${NEED_BEAUTY_SEED}" == "reset" ]]; then
  echo "==> Seeding beauty product catalog"
  python manage.py seed_data --reset || echo "WARN: seed_data failed"
fi

echo "==> Ensuring BusinessSettings row exists"
python - <<'PY'
import os, django
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
django.setup()
from accounts.models import Organization
from business.models import BusinessSettings
org, _ = Organization.objects.get_or_create(slug="default", defaults={"name": "Jordan Fashion Hub"})
s = BusinessSettings.load(org)
s.business_name = s.business_name or "Jordan Fashion Hub"
s.home_title = s.home_title or "Jordan Fashion Hub"
s.gst_enabled = True
if not s.default_gst_rate:
    from decimal import Decimal
    s.default_gst_rate = Decimal("5")
s.save()
print("settings_ok", s.id, s.business_name)
PY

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

# SQLite must be writable by gunicorn (www-data).
# Important: the DIRECTORY must be writable too (for -wal/-shm), not only db.sqlite3.
# A root-owned 775 bill/ still leaves www-data as "other" with no write → readonly DB.
systemctl stop "${BILL_SERVICE_NAME}" 2>/dev/null || true
if [[ -f "${BILL_DIR}/db.sqlite3" ]]; then
  sqlite3 "${BILL_DIR}/db.sqlite3" "PRAGMA wal_checkpoint(TRUNCATE);" 2>/dev/null || true
  rm -f "${BILL_DIR}/db.sqlite3-wal" "${BILL_DIR}/db.sqlite3-shm"
fi

# Traverse path for service user
chmod 711 /root 2>/dev/null || true
chmod a+x "${APP_DIR}" 2>/dev/null || true

# Bill app dir owned by service user so SQLite can create journal/WAL files
chown -R "${APP_USER}:${APP_USER}" \
  "${BILL_DIR}/media" \
  "${BILL_DIR}/staticfiles" \
  "${BILL_DIR}/logs" \
  "${BILL_DIR}/frontend/dist" 2>/dev/null || true
chown "${APP_USER}:${APP_USER}" "${BILL_DIR}" "${BILL_DIR}/db.sqlite3" 2>/dev/null || true
chmod 775 "${BILL_DIR}"
chmod 664 "${BILL_DIR}/db.sqlite3" 2>/dev/null || true
chmod -R a+rX "${BILL_DIR}/frontend/dist" 2>/dev/null || true

# Keep secrets readable by service, not world-writable
chmod 640 "${BILL_ENV_FILE}" 2>/dev/null || true
chown root:"${APP_USER}" "${BILL_ENV_FILE}" 2>/dev/null || true

# Verify the service user can read/write the ledger DB before restart.
su -s /bin/bash "${APP_USER}" -c "cd '${BILL_DIR}' && '${BILL_VENV_DIR}/bin/python' - <<'PY'
import os, django
os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'config.settings')
from pathlib import Path
env_path = Path('.env')
if env_path.exists():
    for line in env_path.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith('#') or '=' not in line:
            continue
        k, v = line.split('=', 1)
        os.environ.setdefault(k.strip(), v.strip().strip(chr(39)).strip(chr(34)))
django.setup()
from django.contrib.auth import get_user_model
from django.db import connection
from business.models import BusinessSettings
from billing.models import Bill
u = get_user_model().objects.filter(username='owner').first()
assert u and u.check_password('Wholesale@2026'), 'owner password mismatch'
s = BusinessSettings.objects.first()
assert s is not None, 'BusinessSettings missing'
with connection.cursor() as cursor:
    cursor.execute('CREATE TABLE IF NOT EXISTS _write_probe (id INTEGER PRIMARY KEY)')
    cursor.execute('INSERT INTO _write_probe DEFAULT VALUES')
    cursor.execute('DELETE FROM _write_probe')
    cursor.execute('DROP TABLE _write_probe')
print('service_user_db_ok', u.username, s.id, 'bills', Bill.objects.count())
PY"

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
