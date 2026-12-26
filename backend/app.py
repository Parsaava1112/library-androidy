
import os
import json
import re
import uuid
import hmac
import secrets
from pathlib import Path
from datetime import datetime, timedelta
from functools import wraps

from dotenv import load_dotenv, dotenv_values

# ==========================================================
# بارگذاری تنظیمات محیطی
# این قسمت باید قبل از import کردن config و ai_service باشد.
# ==========================================================

BASE_DIR = Path(__file__).resolve().parent
ENV_FILE = BASE_DIR / ".env"

# ابتدا تنظیمات فایل .env را بارگذاری می‌کنیم.
load_dotenv(dotenv_path=ENV_FILE, override=False)

# اگر متغیری در محیط سرور تعریف شده اما خالی است،
# مقدار آن را از فایل .env دریافت می‌کنیم.
_env_values = dotenv_values(ENV_FILE)

AI_ENV_KEYS = (
    "CLOUDFLARE_ACCOUNT_ID",
    "CLOUDFLARE_API_TOKEN",
    "CLOUDFLARE_AI_MODEL",
    "CLOUDFLARE_AI_FALLBACK_MODEL",
    "AI_TIMEOUT_SECONDS",
)

for key in AI_ENV_KEYS:
    if not os.getenv(key, "").strip():
        value = _env_values.get(key)
        if value is not None and str(value).strip():
            os.environ[key] = str(value).strip()

# برای سازگاری با os.path.join در ادامه برنامه
BASE_DIR = str(BASE_DIR)


# ==========================================================
# سایر importها
# ==========================================================

from flask import (
    Flask,
    request,
    jsonify,
    send_file,
    send_from_directory,
    abort,
    render_template,
    redirect,
    url_for,
    session,
    flash,
)

from flask_cors import CORS
from flask_limiter import Limiter
from flask_limiter.util import get_remote_address
from werkzeug.utils import secure_filename
from werkzeug.security import check_password_hash
from itsdangerous import URLSafeTimedSerializer, BadSignature, SignatureExpired
from sqlalchemy import distinct, inspect, text, func

from config import (
    UPLOAD_FOLDER,
    DATABASE_URI,
    ALLOWED_EXTENSIONS,
    MAX_CONTENT_LENGTH,
)

from models import (
    db,
    User,
    Book,
    AudioEpisode,
    Rating,
    UserActivity,
    ReadingCircle,
    CircleMember,
    FcmToken,
    UserBookProgress,
    ActivityEvent,
)

from ai.ai_engine import RuleBasedAIEngine
from ai.ai_service import CloudflareLibraryAI


# ==========================================================
# اپلیکیشن Flask
# ==========================================================

app = Flask(__name__)

app.config["UPLOAD_FOLDER"] = UPLOAD_FOLDER
# Never use a known, hard-coded session-signing key. If the deployment has
# not configured SECRET_KEY yet, use an ephemeral key and warn the operator;
# sessions will be invalidated on restart until a persistent key is configured.
_secret_key = os.getenv("SECRET_KEY", "").strip()
if not _secret_key:
    _secret_key = secrets.token_urlsafe(64)
    app.logger.warning(
        "SECRET_KEY is not configured; using a temporary key. "
        "Set a persistent random SECRET_KEY in backend/.env."
    )
app.config["SECRET_KEY"] = _secret_key
app.config["SQLALCHEMY_DATABASE_URI"] = DATABASE_URI
app.config["SQLALCHEMY_TRACK_MODIFICATIONS"] = False
app.config["MAX_CONTENT_LENGTH"] = MAX_CONTENT_LENGTH
app.config["SESSION_COOKIE_HTTPONLY"] = True
app.config["SESSION_COOKIE_SAMESITE"] = "Lax"
app.config["SESSION_COOKIE_SECURE"] = os.getenv("SESSION_COOKIE_SECURE", "false").strip().lower() in {"1", "true", "yes"}
app.config["PERMANENT_SESSION_LIFETIME"] = timedelta(hours=8)


# ==========================================================
# CORS
# ==========================================================

allowed_origins = [
    x.strip()
    for x in os.getenv("CORS_ORIGINS", "").split(",")
    if x.strip()
]

CORS(
    app,
    resources={
        r"/api/*": {
            "origins": allowed_origins or []
        }
    }
)


# ==========================================================
# دیتابیس و محدودیت درخواست‌ها
# ==========================================================

db.init_app(app)

limiter = Limiter(
    get_remote_address,
    app=app,
    default_limits=["300 per hour"],
    storage_uri=os.getenv(
        "RATELIMIT_STORAGE_URI",
        "memory://"
    ),
)


# ==========================================================
# ایجاد جداول
# ==========================================================

with app.app_context():
    try:
        db.create_all()
    except Exception as e:
        if "already exists" not in str(e).lower():
            raise


# ==========================================================
# مهاجرت ساختار دیتابیس
# ==========================================================

def migrate_auth_and_book_text_schema():
    """Upgrade legacy user/book tables while preserving user IDs and history."""

    inspector = inspect(db.engine)
    tables = set(inspector.get_table_names())

    if "users" in tables:
        cols = {
            c["name"]
            for c in inspector.get_columns("users")
        }

        if db.engine.dialect.name == "sqlite" and "national_code" in cols:
            raw = db.engine.raw_connection()

            try:
                cur = raw.cursor()
                cur.execute("PRAGMA foreign_keys=OFF")

                username_expr = (
                    "COALESCE(NULLIF(username, ''), 'legacy_' || id)"
                    if "username" in cols
                    else "'legacy_' || id"
                )

                password_expr = (
                    "COALESCE(NULLIF(password_hash, ''), 'RESET_REQUIRED')"
                    if "password_hash" in cols
                    else "'RESET_REQUIRED'"
                )

                role_expr = (
                    "COALESCE(NULLIF(role, ''), 'user')"
                    if "role" in cols
                    else "'user'"
                )

                select_fields = [
                    "id",
                    username_expr,
                    "name",
                    password_expr,
                    role_expr,
                    "avatar_seed" if "avatar_seed" in cols else "NULL",
                    "avatar_style" if "avatar_style" in cols else "NULL",
                    "avatar_url" if "avatar_url" in cols else "NULL",
                    "bio" if "bio" in cols else "NULL",
                    "theme_preference" if "theme_preference" in cols else "NULL",
                    "created_at" if "created_at" in cols else "NULL",
                ]

                cur.execute("BEGIN")

                cur.execute("""
                    CREATE TABLE users_new (
                        id INTEGER PRIMARY KEY,
                        username VARCHAR(80) NOT NULL UNIQUE,
                        name VARCHAR(100) NOT NULL,
                        password_hash VARCHAR(255) NOT NULL,
                        role VARCHAR(20) NOT NULL DEFAULT 'user',
                        avatar_seed VARCHAR(100),
                        avatar_style VARCHAR(50),
                        avatar_url VARCHAR(500),
                        bio TEXT,
                        theme_preference VARCHAR(20),
                        created_at DATETIME
                    )
                """)

                cur.execute(
                    "INSERT INTO users_new SELECT "
                    + ", ".join(select_fields)
                    + " FROM users"
                )

                cur.execute("DROP TABLE users")
                cur.execute("ALTER TABLE users_new RENAME TO users")

                cur.execute("""
                    CREATE UNIQUE INDEX IF NOT EXISTS
                    ix_users_username ON users(username)
                """)

                raw.commit()
                cur.execute("PRAGMA foreign_keys=ON")

            except Exception:
                raw.rollback()
                raise

            finally:
                raw.close()

        else:
            with db.engine.begin() as conn:

                if "username" not in cols:
                    conn.execute(
                        text(
                            "ALTER TABLE users ADD COLUMN username VARCHAR(80)"
                        )
                    )

                if "password_hash" not in cols:
                    conn.execute(
                        text(
                            "ALTER TABLE users ADD COLUMN password_hash VARCHAR(255)"
                        )
                    )

                if "role" not in cols:
                    conn.execute(
                        text(
                            "ALTER TABLE users ADD COLUMN role VARCHAR(20) DEFAULT 'user'"
                        )
                    )

                conn.execute(
                    text(
                        "UPDATE users SET username = 'legacy_' || id "
                        "WHERE username IS NULL OR username = ''"
                    )
                )

                conn.execute(
                    text(
                        "UPDATE users SET password_hash = 'RESET_REQUIRED' "
                        "WHERE password_hash IS NULL OR password_hash = ''"
                    )
                )

                conn.execute(
                    text(
                        "UPDATE users SET role = 'user' "
                        "WHERE role IS NULL OR role = ''"
                    )
                )

                try:
                    conn.execute(
                        text(
                            "ALTER TABLE users ALTER COLUMN username SET NOT NULL"
                        )
                    )
                except Exception:
                    pass

                if "national_code" in cols:
                    conn.execute(
                        text(
                            "ALTER TABLE users DROP COLUMN national_code"
                        )
                    )

    # Add a custom profile-photo URL without rebuilding or losing existing users.
    if "users" in tables:
        user_cols = {c["name"] for c in inspect(db.engine).get_columns("users")}
        if "avatar_url" not in user_cols:
            with db.engine.begin() as conn:
                conn.execute(text("ALTER TABLE users ADD COLUMN avatar_url VARCHAR(500)"))

    if "books" in tables:
        cols = {
            c["name"]
            for c in inspector.get_columns("books")
        }

        with db.engine.begin() as conn:
            if "extracted_text" not in cols:
                conn.execute(text("ALTER TABLE books ADD COLUMN extracted_text TEXT"))
            if "summary_pdf_path" not in cols:
                conn.execute(text("ALTER TABLE books ADD COLUMN summary_pdf_path VARCHAR(500)"))
            if "summary_text" not in cols:
                conn.execute(text("ALTER TABLE books ADD COLUMN summary_text TEXT"))

    if "user_activities" in tables:
        cols = {c["name"] for c in inspector.get_columns("user_activities")}
        with db.engine.begin() as conn:
            if "reading_seconds" not in cols:
                conn.execute(text("ALTER TABLE user_activities ADD COLUMN reading_seconds INTEGER NOT NULL DEFAULT 0"))
                # Preserve historical minutes when upgrading older activity rows.
                conn.execute(text("UPDATE user_activities SET reading_seconds = COALESCE(minutes_read, 0) * 60 WHERE reading_seconds = 0"))
            if "activity_date" not in cols:
                conn.execute(text("ALTER TABLE user_activities ADD COLUMN activity_date DATE"))
                conn.execute(text("UPDATE user_activities SET activity_date = DATE(last_activity) WHERE activity_date IS NULL"))
            if "local_hour" not in cols:
                conn.execute(text("ALTER TABLE user_activities ADD COLUMN local_hour INTEGER"))

    if "ratings" in tables:
        rating_indexes = {
            item.get("name") for item in inspect(db.engine).get_indexes("ratings")
        }
        if "idx_ratings_book_user_unique" not in rating_indexes:
            # Keep the latest legacy row before enforcing one current rating
            # per account and book. This migration runs only once.
            with db.engine.begin() as conn:
                conn.execute(text(
                    "DELETE FROM ratings WHERE id NOT IN "
                    "(SELECT MAX(id) FROM ratings GROUP BY book_id, user_name)"
                ))
                conn.execute(text(
                    "CREATE UNIQUE INDEX IF NOT EXISTS idx_ratings_book_user_unique "
                    "ON ratings(book_id, user_name)"
                ))


with app.app_context():
    migrate_auth_and_book_text_schema()
    # Migrate legacy one-file audio books to a first episode without losing files.
    for legacy_book in Book.query.filter_by(type="audio").all():
        if legacy_book.audio_episodes:
            continue
        if legacy_book.file_url:
            db.session.add(AudioEpisode(
                book_id=legacy_book.id,
                episode_number=1,
                title=legacy_book.title,
                description="نسخه قدیمی کتاب صوتی؛ به‌صورت قسمت اول منتقل شده است.",
                file_url=legacy_book.file_url,
                file_path=legacy_book.file_path or "",
                file_size=legacy_book.file_size or 0,
                duration_seconds=0,
            ))
    db.session.commit()


# ==========================================================
# راه‌اندازی موتورهای هوش مصنوعی
# ==========================================================

ai_engine = RuleBasedAIEngine()
cloudflare_ai = CloudflareLibraryAI()

# ثبت وضعیت تنظیمات بدون افشای اطلاعات محرمانه
app.logger.info(
    "AI configuration check: account_id=%s, api_token=%s, model=%s",
    bool(os.getenv("CLOUDFLARE_ACCOUNT_ID", "").strip()),
    bool(os.getenv("CLOUDFLARE_API_TOKEN", "").strip()),
    os.getenv(
        "CLOUDFLARE_AI_MODEL",
        "NOT_SET"
    ),
)


# ==========================================================
# مسیرهای پایه
# ==========================================================

APK_PATH = os.path.join(
    BASE_DIR,
    "static",
    "downloads",
    "library.apk"
)

COUNTER_FILE = os.path.join(
    BASE_DIR,
    "downloads_count.json"
)

os.makedirs(
    os.path.join(BASE_DIR, "static", "downloads"),
    exist_ok=True
)

os.makedirs(
    os.path.join(BASE_DIR, "static", "images"),
    exist_ok=True
)


APP_INFO = {
    "name": "کتابخانه مدرسه استعدادهای درخشان شهید بهشتی",
    "school": "ناحیه ۲ شهرری — متوسطه اول",
    "version": "2.0.0",
    "description": (
        "اپلیکیشن رسمی کتابخانه آنلاین مدرسه استعدادهای درخشان شهید بهشتی ناحیه ۲ شهرری. "
        "با این اپلیکیشن می‌توانید به کتاب‌های دیجیتال، کتاب‌های صوتی چندقسمتی و کتاب‌های انگلیسی دسترسی داشته باشید."
    ),
}


# ==========================================================
# پوشه‌های آپلود
# ==========================================================

for folder in ["books", "audio", "covers", "summaries", "avatars"]:
    os.makedirs(
        os.path.join(UPLOAD_FOLDER, folder),
        exist_ok=True
    )


# ==========================================================
# توابع کمکی کتابخانه
# ==========================================================

def allowed_file(filename):
    return (
        "." in filename
        and filename.rsplit(".", 1)[1].lower() in ALLOWED_EXTENSIONS
    )


def allowed_image(filename):
    return (
        "." in filename
        and filename.rsplit(".", 1)[1].lower()
        in {"jpg", "jpeg", "png", "webp", "jfif"}
    )


def valid_media_signature(file_obj, extension):
    """Check basic file signatures; extensions/MIME headers alone are not trusted."""

    head = file_obj.stream.read(16)
    file_obj.stream.seek(0)

    ext = extension.lower()

    if ext == "pdf":
        return head.startswith(b"%PDF-")

    if ext == "mp3":
        return (
            head.startswith(b"ID3")
            or (
                len(head) >= 2
                and head[0] == 0xFF
                and (head[1] & 0xE0) == 0xE0
            )
        )

    if ext == "wav":
        return (
            head.startswith(b"RIFF")
            and head[8:12] == b"WAVE"
        )

    if ext == "ogg":
        return head.startswith(b"OggS")

    return False


def valid_image_signature(file_obj):
    head = file_obj.stream.read(16)
    file_obj.stream.seek(0)

    return (
        head.startswith(b"\x89PNG\r\n\x1a\n")
        or head.startswith(b"\xff\xd8\xff")
        or (
            head.startswith(b"RIFF")
            and head[8:12] == b"WEBP"
        )
    )


def get_download_count() -> int:
    if os.path.exists(COUNTER_FILE):
        try:
            with open(COUNTER_FILE, "r", encoding="utf-8") as f:
                return int(json.load(f).get("count", 0))
        except Exception:
            return 0

    return 0


def increment_download_count() -> int:
    count = get_download_count() + 1

    try:
        with open(COUNTER_FILE, "w", encoding="utf-8") as f:
            json.dump(
                {"count": count},
                f,
                ensure_ascii=False
            )
    except Exception:
        pass

    return count


def get_apk_size() -> str:
    if not os.path.exists(APK_PATH):
        return "نامشخص"

    size = os.path.getsize(APK_PATH)

    units = [
        "بایت",
        "کیلوبایت",
        "مگابایت",
        "گیگابایت"
    ]

    for unit in units:
        if size < 1024:
            return f"{size:.1f} {unit}"

        size /= 1024

    return f"{size:.1f} ترابایت"


@app.context_processor
def inject_globals():
    return {
        "current_year": datetime.now().year
    }


# ==========================================================
# احراز هویت مدیریت
# ==========================================================

def admin_required(fn):
    """Protect management endpoints with a server-side admin secret."""

    @wraps(fn)
    def wrapper(*args, **kwargs):

        expected = os.getenv(
            "ADMIN_API_KEY",
            ""
        ).strip()

        supplied = request.headers.get(
            "X-Admin-Key",
            ""
        )

        if not expected:
            return jsonify({
                "error": "کلید مدیریت روی سرور تنظیم نشده است"
            }), 503

        if not hmac.compare_digest(expected, supplied):
            return jsonify({
                "error": "دسترسی غیرمجاز"
            }), 401

        return fn(*args, **kwargs)

    return wrapper


def _admin_csrf_token():
    token = session.get("_admin_csrf_token")
    if not token:
        token = secrets.token_urlsafe(32)
        session["_admin_csrf_token"] = token
    return token


app.jinja_env.globals["admin_csrf_token"] = _admin_csrf_token


def _valid_admin_csrf():
    supplied = request.form.get("csrf_token", "")
    expected = session.get("_admin_csrf_token", "")
    return bool(expected and supplied and hmac.compare_digest(expected, supplied))


def _user_token_serializer():
    return URLSafeTimedSerializer(
        app.config["SECRET_KEY"],
        salt="shahid-library-user-auth-v1",
    )


def _create_user_token(user):
    return _user_token_serializer().dumps({"user_id": int(user.id)})


def _verified_user_id():
    authorization = request.headers.get("Authorization", "")
    if not authorization.lower().startswith("bearer "):
        return None
    token = authorization[7:].strip()
    if not token:
        return None
    try:
        payload = _user_token_serializer().loads(token, max_age=60 * 60 * 24 * 30)
        user_id = int(payload.get("user_id"))
        return user_id if db.session.get(User, user_id) else None
    except (BadSignature, SignatureExpired, TypeError, ValueError, AttributeError):
        return None


def user_required(fn):
    """Require a signed, time-limited user token for user-owned uploads."""
    @wraps(fn)
    def wrapper(*args, **kwargs):
        authenticated_id = _verified_user_id()
        if authenticated_id is None:
            return jsonify({"error": "برای این عملیات ابتدا وارد حساب کاربری شوید."}), 401
        requested_id = kwargs.get("user_id")
        if requested_id is not None and int(requested_id) != authenticated_id:
            return jsonify({"error": "اجازه تغییر پروفایل کاربر دیگری را ندارید."}), 403
        return fn(*args, **kwargs)
    return wrapper


def admin_web_required(fn):
    @wraps(fn)
    def wrapper(*args, **kwargs):
        if not session.get("admin_authenticated"):
            return redirect(url_for("admin_login", next=request.path))
        return fn(*args, **kwargs)
    return wrapper


def _is_admin_password_valid(password):
    configured_hash = os.getenv("ADMIN_PASSWORD_HASH", "").strip()
    configured_password = os.getenv("ADMIN_PASSWORD", "")
    if configured_hash:
        try:
            return check_password_hash(configured_hash, password)
        except (ValueError, TypeError):
            app.logger.exception("Invalid ADMIN_PASSWORD_HASH configuration")
            return False
    if configured_password:
        return hmac.compare_digest(configured_password, password)
    return False


# ==========================================================
# ۰. صفحه دانلود اپلیکیشن
# ==========================================================

@app.route("/library")
@app.route("/download/app/library", methods=["GET"])
def library_index():

    return render_template(
        "index.html",
        app=APP_INFO,
        size=get_apk_size(),
        downloads=get_download_count(),
        available=os.path.exists(APK_PATH),
    )


@app.route("/download", methods=["GET"])
def download_apk():

    if not os.path.exists(APK_PATH):
        abort(404)

    increment_download_count()

    return send_file(
        APK_PATH,
        as_attachment=True,
        download_name="SchoolLibrary-Beheshti.apk",
        mimetype="application/vnd.android.package-archive",
    )


@app.route("/api/app-info", methods=["GET"])
def api_app_info():

    return jsonify({
        "name": APP_INFO["name"],
        "version": APP_INFO["version"],
        "size": get_apk_size(),
        "downloads": get_download_count(),
        "available": os.path.exists(APK_PATH),
    })


# ==========================================================
# ۱. سلامت سرور
# ==========================================================

@app.route("/api/health", methods=["GET"])
def health_check():

    return jsonify({
        "status": "ok",
        "time": datetime.utcnow().isoformat(),
        "service": "Shahid Beheshti School Library API",
    }), 200


# ==========================================================
# ۲. احراز هویت کاربران
# ==========================================================

@app.route("/api/register", methods=["POST"])
@limiter.limit("5 per minute")
def register():

    data = request.get_json(silent=True) or {}

    username = str(data.get("username", "")).strip()
    name = str(data.get("name") or username).strip()
    password = str(data.get("password", ""))

    if not username or len(username) < 3 or len(username) > 40:
        return jsonify({
            "error": "نام کاربری باید بین ۳ تا ۴۰ نویسه باشد"
        }), 400

    if not re.fullmatch(r"[\w .-]+", username, flags=re.UNICODE):
        return jsonify({
            "error": "نام کاربری می‌تواند شامل حروف، عدد و . _ - باشد و نباید فاصله داشته باشد"
        }), 400

    if len(password) != 6:
        return jsonify({
            "error": "رمز عبور باید دقیقاً ۶ نویسه باشد"
        }), 400

    if len(name) < 2 or len(name) > 100:
        return jsonify({
            "error": "نام نمایشی نامعتبر است"
        }), 400

    if User.query.filter_by(username=username).first():
        return jsonify({
            "error": "این نام کاربری قبلاً ثبت شده است"
        }), 409

    user = User(
        username=username,
        name=name,
        role="user",
        avatar_seed=username,
        avatar_style="adventurer"
    )

    user.set_password(password)

    db.session.add(user)
    db.session.commit()

    return jsonify({
        "message": "ثبت‌نام موفق بود",
        "user": user.to_dict(),
        "token": _create_user_token(user),
    }), 201


@app.route("/api/login", methods=["POST"])
@limiter.limit("5 per minute")
def login():

    data = request.get_json(silent=True) or {}

    username = str(data.get("username", "")).strip()
    password = str(data.get("password", ""))

    if not username or not password:
        return jsonify({
            "error": "نام کاربری و رمز عبور الزامی است"
        }), 400

    user = User.query.filter_by(username=username).first()

    if not user or not user.check_password(password):
        return jsonify({
            "error": "نام کاربری یا رمز عبور نادرست است"
        }), 401

    return jsonify({
        "message": "ورود موفق",
        "user": user.to_dict(),
        "token": _create_user_token(user),
    }), 200


# ==========================================================
# ۳. پروفایل کاربر
# ==========================================================

@app.route("/api/users/<int:user_id>", methods=["GET"])
def get_user(user_id):

    user = User.query.get_or_404(user_id)

    return jsonify({
        "user": user.to_dict()
    }), 200


@app.route("/api/users/<int:user_id>", methods=["PUT"])
def update_user(user_id):

    user = User.query.get_or_404(user_id)
    data = request.get_json(silent=True) or {}
    previous_avatar_url = user.avatar_url

    for field in (
        "name",
        "bio",
        "avatar_seed",
        "avatar_style",
        "avatar_url",
        "theme_preference"
    ):
        if field in data:
            setattr(user, field, data[field])

    db.session.commit()

    if (
        previous_avatar_url
        and previous_avatar_url.startswith("/api/avatars/")
        and user.avatar_url != previous_avatar_url
    ):
        previous_name = os.path.basename(previous_avatar_url)
        previous_path = os.path.join(UPLOAD_FOLDER, "avatars", previous_name)
        if os.path.isfile(previous_path):
            try:
                os.remove(previous_path)
            except OSError:
                app.logger.warning("Could not remove cleared avatar for user %s", user.id)

    return jsonify({
        "message": "پروفایل بروزرسانی شد",
        "user": user.to_dict()
    }), 200


@app.route("/api/users/<int:user_id>/avatar", methods=["POST"])
@limiter.limit("10 per minute")
@user_required
def upload_user_avatar(user_id):
    user = User.query.get_or_404(user_id)
    uploaded = request.files.get("file") or request.files.get("avatar")
    if not uploaded or not uploaded.filename:
        return jsonify({"error": "تصویری انتخاب نشده است"}), 400
    extension = uploaded.filename.rsplit(".", 1)[-1].lower() if "." in uploaded.filename else ""
    if extension not in {"jpg", "jpeg", "png", "webp", "jfif"} or not allowed_image(uploaded.filename):
        return jsonify({"error": "فرمت تصویر باید JPG، PNG یا WEBP باشد"}), 400
    if not valid_image_signature(uploaded):
        return jsonify({"error": "محتوای فایل تصویر معتبر نیست"}), 400
    uploaded.stream.seek(0, os.SEEK_END)
    size = uploaded.stream.tell()
    uploaded.stream.seek(0)
    if size <= 0 or size > 5 * 1024 * 1024:
        return jsonify({"error": "حجم تصویر باید کمتر از ۵ مگابایت باشد"}), 400

    safe_extension = "jpg" if extension == "jpeg" else extension
    filename = f"user_{user.id}_{uuid.uuid4().hex}.{safe_extension}"
    avatar_dir = os.path.join(UPLOAD_FOLDER, "avatars")
    os.makedirs(avatar_dir, exist_ok=True)
    target = os.path.join(avatar_dir, filename)
    uploaded.save(target)

    old_url = user.avatar_url
    user.avatar_url = f"/api/avatars/{filename}"
    try:
        db.session.commit()
    except Exception:
        db.session.rollback()
        try:
            os.remove(target)
        except OSError:
            app.logger.exception("Failed to clean an unsuccessful avatar upload")
        raise

    if old_url and old_url.startswith("/api/avatars/"):
        old_name = os.path.basename(old_url)
        old_path = os.path.join(avatar_dir, old_name)
        if os.path.isfile(old_path) and old_path != target:
            try:
                os.remove(old_path)
            except OSError:
                app.logger.warning("Could not remove previous avatar for user %s", user.id)

    return jsonify({"message": "تصویر پروفایل ذخیره شد", "user": user.to_dict()}), 201


@app.route("/api/avatars/<path:filename>", methods=["GET"])
def serve_user_avatar(filename):
    avatar_root = os.path.realpath(os.path.join(UPLOAD_FOLDER, "avatars"))
    safe_name = os.path.basename(filename)
    path = os.path.realpath(os.path.join(avatar_root, safe_name))
    if os.path.commonpath([avatar_root, path]) != avatar_root or not os.path.isfile(path):
        abort(404)
    return send_from_directory(avatar_root, safe_name, conditional=True, max_age=86400)


# ==========================================================
# ۴. FCM Token
# ==========================================================

@app.route("/api/users/<int:user_id>/fcm-token", methods=["POST"])
def register_fcm_token(user_id):

    User.query.get_or_404(user_id)

    data = request.get_json(silent=True) or {}
    token = data.get("fcm_token")

    if not token:
        return jsonify({
            "error": "توکن الزامی است"
        }), 400

    existing = FcmToken.query.filter_by(token=token).first()

    if existing:
        existing.user_id = user_id
    else:
        db.session.add(
            FcmToken(
                user_id=user_id,
                token=token
            )
        )

    db.session.commit()

    return jsonify({
        "message": "توکن ثبت شد"
    }), 201


# ==========================================================
# ۵. کتاب‌ها
# ==========================================================

@app.route("/api/books", methods=["GET"])
def get_books():

    # Historical video rows stay in storage but are no longer exposed.
    query = Book.query.filter(Book.type != "video")

    for param in (
        "type",
        "category",
        "language",
        "level"
    ):
        value = request.args.get(param)

        if value:
            query = query.filter_by(**{
                param: value
            })

    books = query.order_by(
        Book.created_at.desc()
    ).all()

    return jsonify([
        book.to_dict()
        for book in books
    ]), 200


@app.route("/api/english/levels", methods=["GET"])
def get_english_levels():

    levels = (
        db.session.query(
            Book.level,
            db.func.count(Book.id).label("count")
        )
        .filter(Book.language == "en")
        .filter(Book.type != "video")
        .filter(Book.level.is_not(None))
        .group_by(Book.level)
        .all()
    )

    order = [
        "beginner",
        "elementary",
        "intermediate",
        "upper",
        "advanced"
    ]

    level_counts = {
        level: count
        for level, count in levels
    }

    result = [
        {
            "key": level,
            "label": _level_label_fa(level),
            "count": level_counts.get(level, 0),
        }
        for level in order
    ]

    return jsonify(result), 200


def _level_label_fa(level):

    return {
        "beginner": "مبتدی",
        "elementary": "پایه",
        "intermediate": "متوسط",
        "upper": "متوسط بالا",
        "advanced": "پیشرفته",
    }.get(level, level)


@app.route("/api/books/<int:book_id>", methods=["GET"])
def get_book(book_id):

    book = Book.query.get_or_404(book_id)
    if book.type == "video":
        abort(404)
    return jsonify(book.to_dict()), 200


# ==========================================================
# کتاب صوتی چندقسمتی
# ==========================================================

@app.route("/api/books/<int:book_id>/episodes", methods=["GET"])
def get_audio_book_episodes(book_id):
    book = Book.query.get_or_404(book_id)
    if book.type != "audio":
        return jsonify({"error": "این اثر کتاب صوتی نیست"}), 400
    episodes = AudioEpisode.query.filter_by(book_id=book.id).order_by(
        AudioEpisode.episode_number.asc()
    ).all()
    return jsonify([episode.to_dict() for episode in episodes]), 200


@app.route("/api/admin/audio-books", methods=["POST"])
@admin_required
def create_audio_book():
    data = request.get_json(silent=True) or {}
    title = str(data.get("title", "")).strip()
    if not title:
        return jsonify({"error": "عنوان کتاب الزامی است"}), 400
    book = Book(
        title=title[:200],
        author=str(data.get("author", "")).strip()[:200],
        description=str(data.get("description", "")).strip(),
        cover_url=str(data.get("cover_url", "")).strip() or None,
        cover_path=str(data.get("cover_path", "")).strip() or None,
        file_url="",
        file_path="",
        file_size=0,
        type="audio",
        category=str(data.get("category", "کتاب صوتی")).strip() or "کتاب صوتی",
        language=str(data.get("language", "fa")).strip() or "fa",
    )
    db.session.add(book)
    db.session.commit()
    return jsonify({"message": "کتاب صوتی ساخته شد", "book": book.to_dict()}), 201


@app.route("/api/admin/books/<int:book_id>/episodes", methods=["POST"])
@admin_required
def upload_audio_episode(book_id):
    book = Book.query.get_or_404(book_id)
    if book.type != "audio":
        return jsonify({"error": "ابتدا یک کتاب صوتی بسازید"}), 400
    if "file" not in request.files:
        return jsonify({"error": "فایل صوتی ارسال نشده است"}), 400
    audio_file = request.files["file"]
    if not audio_file.filename or "." not in audio_file.filename:
        return jsonify({"error": "نام فایل صوتی نامعتبر است"}), 400
    extension = audio_file.filename.rsplit(".", 1)[-1].lower()
    if extension not in {"mp3", "wav", "ogg"} or not allowed_file(audio_file.filename):
        return jsonify({"error": "فقط فایل MP3، WAV یا OGG مجاز است"}), 400
    if not valid_media_signature(audio_file, extension):
        return jsonify({"error": "محتوای فایل با پسوند آن مطابقت ندارد"}), 400
    try:
        episode_number = int(request.form.get("episode_number", "1"))
        duration_seconds = max(0, int(request.form.get("duration_seconds", "0")))
    except (TypeError, ValueError):
        return jsonify({"error": "شماره قسمت و مدت‌زمان باید عدد صحیح باشند"}), 400
    if episode_number < 1:
        return jsonify({"error": "شماره قسمت باید بزرگ‌تر از صفر باشد"}), 400
    if AudioEpisode.query.filter_by(book_id=book.id, episode_number=episode_number).first():
        return jsonify({"error": "این شماره قسمت قبلاً ثبت شده است"}), 409

    safe_name = secure_filename(audio_file.filename)
    unique_name = f"{uuid.uuid4().hex}_{safe_name}"
    file_path = os.path.join(UPLOAD_FOLDER, "audio", unique_name)
    audio_file.save(file_path)
    try:
        episode = AudioEpisode(
            book_id=book.id,
            episode_number=episode_number,
            title=str(request.form.get("title", "")).strip()[:200] or f"قسمت {episode_number}",
            description=str(request.form.get("description", "")).strip(),
            file_url="pending",
            file_path=file_path,
            file_size=os.path.getsize(file_path),
            duration_seconds=duration_seconds,
        )
        db.session.add(episode)
        db.session.flush()
        episode.file_url = f"/api/audio-episodes/{episode.id}/file"
        book.file_size = (book.file_size or 0) + episode.file_size
        db.session.commit()
    except Exception:
        db.session.rollback()
        try:
            if os.path.isfile(file_path):
                os.remove(file_path)
        except OSError:
            app.logger.exception("Could not clean failed audio upload: %s", file_path)
        app.logger.exception("Could not register audio episode for book %s", book.id)
        return jsonify({"error": "ثبت قسمت صوتی انجام نشد"}), 500

    return jsonify({"message": "قسمت صوتی ثبت شد", "episode": episode.to_dict()}), 201


@app.route("/api/audio-episodes/<int:episode_id>/file", methods=["GET"])
def stream_audio_episode(episode_id):
    episode = AudioEpisode.query.get_or_404(episode_id)
    if not episode.file_path or not os.path.isfile(episode.file_path):
        abort(404)
    extension = os.path.splitext(episode.file_path)[1].lower()
    mimetype = {".mp3": "audio/mpeg", ".wav": "audio/wav", ".ogg": "audio/ogg"}.get(extension, "application/octet-stream")
    return send_file(
        episode.file_path,
        mimetype=mimetype,
        as_attachment=request.args.get("download") == "1",
        download_name=os.path.basename(episode.file_path),
        conditional=True,
    )


@app.route("/api/admin/audio-episodes/<int:episode_id>", methods=["DELETE"])
@admin_required
def delete_audio_episode(episode_id):
    episode = AudioEpisode.query.get_or_404(episode_id)
    path = episode.file_path
    book = Book.query.get(episode.book_id)
    if book:
        book.file_size = max(0, (book.file_size or 0) - (episode.file_size or 0))
    db.session.delete(episode)
    db.session.commit()
    if path and os.path.isfile(path):
        try:
            os.remove(path)
        except OSError:
            app.logger.exception("Could not remove deleted audio episode file: %s", path)
    return jsonify({"message": "قسمت صوتی حذف شد"}), 200


# ==========================================================
# ۶. آپلود کتاب PDF و کاور
# ==========================================================

@app.route("/api/upload", methods=["POST"])
@admin_required
def upload_file():

    if "file" not in request.files:
        return jsonify({
            "error": "فایلی ارسال نشده است"
        }), 400

    file = request.files["file"]
    cover = request.files.get("cover")

    book_type = request.form.get("type", "pdf")
    title = request.form.get("title")
    author = request.form.get("author", "")
    description = request.form.get("description", "")
    category = request.form.get("category", "")

    if not title:
        return jsonify({
            "error": "عنوان کتاب الزامی است"
        }), 400

    if book_type != "pdf":
        return jsonify({
            "error": "این مسیر فقط برای PDF است؛ برای کتاب صوتی از API کتاب صوتی و قسمت‌ها استفاده کنید."
        }), 400

    if not file.filename:
        return jsonify({
            "error": "نام فایل خالی است"
        }), 400

    extension = file.filename.rsplit(".", 1)[-1].lower()

    if book_type == "pdf" and extension != "pdf":
        return jsonify({
            "error": "برای کتاب متنی فقط PDF مجاز است"
        }), 400

    if not allowed_file(file.filename):
        return jsonify({
            "error": "فرمت فایل مجاز نیست"
        }), 400

    if not valid_media_signature(file, extension):
        return jsonify({
            "error": "محتوای فایل با پسوند آن مطابقت ندارد"
        }), 400

    original_name = secure_filename(file.filename)

    unique_name = (
        f"{uuid.uuid4().hex}_{original_name}"
    )

    subfolder = "books"

    file_path = os.path.join(
        UPLOAD_FOLDER,
        subfolder,
        unique_name
    )

    file.save(file_path)

    file_size = os.path.getsize(file_path)

    extracted_text = ""

    if book_type == "pdf":
        try:
            from pypdf import PdfReader

            reader = PdfReader(
                file_path,
                strict=False
            )

            extracted_pages = []
            total_chars = 0

            for page in reader.pages[:500]:

                page_text = (
                    page.extract_text() or ""
                ).strip()

                if page_text:
                    extracted_pages.append(page_text)
                    total_chars += len(page_text)

                if total_chars >= 500000:
                    break

            extracted_text = "\n\n".join(
                extracted_pages
            )[:500000]

        except Exception as exc:
            app.logger.warning(
                "PDF text extraction failed for %s: %s",
                unique_name,
                exc
            )

    file_url = (
        f"/api/download/{subfolder}/{unique_name}"
    )

    cover_url = None
    cover_path = None

    if (
        cover
        and cover.filename
        and allowed_image(cover.filename)
        and valid_image_signature(cover)
    ):

        ext = cover.filename.rsplit(".", 1)[-1].lower()

        cover_name = (
            f"{uuid.uuid4().hex}.{ext}"
        )

        cover_path = os.path.join(
            UPLOAD_FOLDER,
            "covers",
            cover_name
        )

        cover.save(cover_path)

        cover_url = (
            f"/api/covers/{cover_name}"
        )

    book = Book(
        title=title,
        author=author,
        description=description,
        extracted_text=extracted_text,
        cover_url=cover_url,
        cover_path=cover_path,
        file_url=file_url,
        file_path=file_path,
        file_size=file_size,
        type=book_type,
        category=category,
    )

    db.session.add(book)
    db.session.commit()

    return jsonify({
        "message": "فایل با موفقیت آپلود شد",
        "book": book.to_dict()
    }), 201


# ==========================================================
# خلاصه PDF رسمی هر کتاب (فایل بارگذاری‌شده توسط مدیر)
# ==========================================================

@app.route("/api/admin/books/<int:book_id>/summary-pdf", methods=["POST"])
@admin_required
@limiter.limit("10 per minute")
def upload_book_summary_pdf(book_id):
    book = db.session.get(Book, book_id)
    if not book or book.type != "pdf":
        return jsonify({"error": "خلاصه فقط برای کتاب‌های متنی قابل ثبت است؛ کتاب صوتی به خلاصه نیاز ندارد."}), 400

    uploaded = request.files.get("file") or request.files.get("summary")
    if not uploaded or not uploaded.filename:
        return jsonify({"error": "فایل PDF خلاصه ارسال نشده است"}), 400
    if not uploaded.filename.lower().endswith(".pdf") or not valid_media_signature(uploaded, "pdf"):
        return jsonify({"error": "فایل ارسالی یک PDF معتبر نیست"}), 400

    safe_name = f"book_{book.id}_{uuid.uuid4().hex}.pdf"
    summary_path = os.path.join(UPLOAD_FOLDER, "summaries", safe_name)
    uploaded.save(summary_path)

    extracted = ""
    try:
        from pypdf import PdfReader
        reader = PdfReader(summary_path, strict=False)
        parts = []
        total_chars = 0
        for page in reader.pages[:120]:
            page_text = (page.extract_text() or "").strip()
            if page_text:
                parts.append(page_text)
                total_chars += len(page_text)
            if total_chars >= 100000:
                break
        extracted = "\n\n".join(parts)[:100000]
    except Exception as exc:
        app.logger.warning("Summary PDF text extraction failed for book %s: %s", book.id, type(exc).__name__)

    old_path = book.summary_pdf_path
    book.summary_pdf_path = summary_path
    book.summary_text = extracted
    db.session.commit()

    if old_path and os.path.isfile(old_path) and os.path.realpath(old_path) != os.path.realpath(summary_path):
        try:
            os.remove(old_path)
        except OSError:
            app.logger.warning("Could not remove previous summary PDF for book %s", book.id)

    return jsonify({
        "message": "PDF خلاصه با موفقیت ثبت شد",
        "book_id": book.id,
        "has_summary_pdf": True,
        "summary_text_extracted": bool(extracted),
        "summary_pdf_url": f"/api/books/{book.id}/summary-pdf",
    }), 201


@app.route("/api/books/<int:book_id>/summary-pdf", methods=["GET"])
def get_book_summary_pdf(book_id):
    book = db.session.get(Book, book_id)
    if not book or book.type != "pdf" or not book.summary_pdf_path:
        return jsonify({"error": "برای این کتاب فایل خلاصه‌ای در دسترس نیست"}), 404
    path = os.path.realpath(book.summary_pdf_path)
    summary_root = os.path.realpath(os.path.join(UPLOAD_FOLDER, "summaries"))
    if os.path.commonpath([summary_root, path]) != summary_root or not os.path.isfile(path):
        return jsonify({"error": "فایل خلاصه روی سرور پیدا نشد"}), 404
    return send_file(path, mimetype="application/pdf", as_attachment=False, download_name=f"summary_{book.id}.pdf", conditional=True)


# ==========================================================
# ۶.۱ استخراج متن PDFهای قبلی
# ==========================================================

@app.route("/api/admin/extract-pdfs", methods=["POST"])
@admin_required
@limiter.limit("2 per minute")
def extract_existing_pdfs():

    from pypdf import PdfReader

    books = (
        Book.query
        .filter_by(type="pdf")
        .filter(
            (Book.extracted_text.is_(None))
            | (Book.extracted_text == "")
        )
        .limit(100)
        .all()
    )

    processed = 0
    failed = 0

    for book in books:

        try:

            if (
                not book.file_path
                or not os.path.isfile(book.file_path)
            ):
                failed += 1
                continue

            reader = PdfReader(
                book.file_path,
                strict=False
            )

            pages = []
            total = 0

            for page in reader.pages[:500]:

                page_text = (
                    page.extract_text() or ""
                ).strip()

                if page_text:
                    pages.append(page_text)
                    total += len(page_text)

                if total >= 500000:
                    break

            book.extracted_text = (
                "\n\n".join(pages)[:500000]
            )

            processed += 1

        except Exception as exc:

            app.logger.warning(
                "Existing PDF extraction failed for book %s: %s",
                book.id,
                exc
            )

            failed += 1

    db.session.commit()

    remaining = (
        Book.query
        .filter_by(type="pdf")
        .filter(
            (Book.extracted_text.is_(None))
            | (Book.extracted_text == "")
        )
        .count()
    )

    return jsonify({
        "processed": processed,
        "failed": failed,
        "remaining": remaining
    }), 200


# ==========================================================
# ۷. آپلود کاور جداگانه
# ==========================================================

@app.route("/api/upload-cover", methods=["POST"])
@admin_required
def upload_cover():

    if "cover" not in request.files:
        return jsonify({
            "error": "کاور ارسال نشده"
        }), 400

    file = request.files["cover"]
    book_id = request.form.get("book_id")

    if not file.filename:
        return jsonify({
            "error": "نام فایل خالی"
        }), 400

    if (
        not allowed_image(file.filename)
        or not valid_image_signature(file)
    ):
        return jsonify({
            "error": "محتوای تصویر معتبر نیست"
        }), 400

    ext = file.filename.rsplit(".", 1)[-1].lower()

    unique_name = (
        f"{uuid.uuid4().hex}.{ext}"
    )

    cover_path = os.path.join(
        UPLOAD_FOLDER,
        "covers",
        unique_name
    )

    file.save(cover_path)

    cover_url = (
        f"/api/covers/{unique_name}"
    )

    if book_id:

        book = Book.query.get(book_id)

        if book:
            book.cover_url = cover_url
            book.cover_path = cover_path
            db.session.commit()

    return jsonify({
        "message": "کاور آپلود شد",
        "cover_url": cover_url
    }), 201


# ==========================================================
# ۸. دانلود فایل
# ==========================================================

@app.route("/api/download/<folder>/<filename>", methods=["GET"])
def download_file(folder, filename):

    safe_folder = os.path.basename(folder)
    safe_filename = os.path.basename(filename)

    if (
        safe_folder not in {"books", "audio"}
        or safe_filename != filename
    ):
        abort(404)

    file_path = os.path.join(
        UPLOAD_FOLDER,
        safe_folder,
        safe_filename
    )

    if not os.path.exists(file_path):
        abort(404)

    return send_file(
        file_path,
        as_attachment=True
    )


# ==========================================================
# ۹. نمایش کاور
# ==========================================================

@app.route("/api/covers/<filename>", methods=["GET"])
def serve_cover(filename):

    safe_name = os.path.basename(filename)

    path = os.path.join(
        UPLOAD_FOLDER,
        "covers",
        safe_name
    )

    if not os.path.exists(path):
        abort(404)

    ext = safe_name.rsplit(".", 1)[-1].lower()

    mimetype = {
        "jpg": "image/jpeg",
        "jpeg": "image/jpeg",
        "png": "image/png",
        "webp": "image/webp"
    }.get(ext, "image/jpeg")

    return send_file(
        path,
        mimetype=mimetype
    )


# ==========================================================
# ۱۰. امتیازات
# ==========================================================

@app.route("/api/ratings", methods=["POST"])
def add_rating():

    data = request.get_json(silent=True) or {}

    book_id = data.get("book_id")
    user_name = data.get("user_name")
    rating_value = data.get("rating")
    comment = data.get("comment", "")

    if (
        book_id is None
        or not user_name
        or rating_value is None
    ):
        return jsonify({
            "error": "اطلاعات ناقص است"
        }), 400

    try:

        book_id = int(book_id)
        rating_value = float(rating_value)

        if not 0 <= rating_value <= 5:
            return jsonify({
                "error": "امتیاز باید بین ۰ و ۵ باشد"
            }), 400

    except (ValueError, TypeError):

        return jsonify({
            "error": "امتیاز نامعتبر است"
        }), 400

    book = db.session.get(
        Book,
        book_id
    )

    if not book:
        return jsonify({
            "error": "کتاب پیدا نشد"
        }), 404

    user_name = str(user_name).strip()[:100]
    comment = str(comment or "").strip()[:2000]

    rating = Rating.query.filter_by(
        book_id=book_id,
        user_name=user_name
    ).first()

    if rating:

        rating.rating = rating_value
        rating.comment = comment

    else:

        rating = Rating(
            book_id=book_id,
            user_name=user_name,
            rating=rating_value,
            comment=comment
        )

        db.session.add(rating)

    db.session.flush()

    aggregate = (
        db.session.query(
            db.func.avg(Rating.rating),
            db.func.count(Rating.id)
        )
        .filter_by(book_id=book_id)
        .first()
    )

    book.rating = float(aggregate[0] or 0)
    book.rating_count = int(aggregate[1] or 0)

    db.session.commit()

    return jsonify({
        "message": "امتیاز ثبت شد",
        "rating": rating.to_dict()
    }), 201


@app.route("/api/ratings/<int:book_id>", methods=["GET"])
def get_ratings(book_id):

    ratings = (
        Rating.query
        .filter_by(book_id=book_id)
        .order_by(Rating.created_at.desc())
        .all()
    )

    return jsonify([
        rating.to_dict()
        for rating in ratings
    ]), 200


# ==========================================================
# ۱۱. حلقه‌های مطالعه
# ==========================================================

@app.route("/api/circles", methods=["GET"])
def get_circles():

    circles = ReadingCircle.query.all()

    result = []

    for circle in circles:

        book_data = None

        if circle.book_id:

            book = Book.query.get(
                circle.book_id
            )

            if book:
                book_data = book.to_dict()

        result.append({
            "id": circle.id,
            "name": circle.name,
            "description": circle.description,
            "book": book_data,
            "member_count": len(circle.members),
            "created_at": circle.created_at.isoformat(),
        })

    return jsonify(result), 200


@app.route("/api/circles", methods=["POST"])
def create_circle():

    data = request.get_json(silent=True) or {}

    if not data.get("name") or not data.get("user_id"):
        return jsonify({
            "error": "نام و کاربر الزامی است"
        }), 400

    circle = ReadingCircle(
        name=data["name"],
        description=data.get("description", ""),
        book_id=data.get("book_id"),
        created_by=data["user_id"],
    )

    db.session.add(circle)
    db.session.commit()

    db.session.add(
        CircleMember(
            circle_id=circle.id,
            user_id=data["user_id"]
        )
    )

    db.session.commit()

    return jsonify({
        "message": "حلقه مطالعه ایجاد شد",
        "circle_id": circle.id
    }), 201


@app.route("/api/circles/<int:circle_id>/join", methods=["POST"])
def join_circle(circle_id):

    data = request.get_json(silent=True) or {}

    user_id = data.get("user_id")

    if not user_id:
        return jsonify({
            "error": "کاربر الزامی است"
        }), 400

    ReadingCircle.query.get_or_404(circle_id)

    existing = CircleMember.query.filter_by(
        circle_id=circle_id,
        user_id=user_id
    ).first()

    if existing:
        return jsonify({
            "error": "قبلاً عضو شده‌اید"
        }), 400

    db.session.add(
        CircleMember(
            circle_id=circle_id,
            user_id=user_id
        )
    )

    db.session.commit()

    return jsonify({
        "message": "عضو شدید"
    }), 201


# ==========================================================
# ۱۲. جدول امتیازات
# ==========================================================



# ==========================================================
# ۱۳. هوش مصنوعی
# ==========================================================

@app.route("/api/ai/recommendations/<int:user_id>", methods=["GET"])
def get_recommendations(user_id):

    user = User.query.get_or_404(user_id)

    limit = request.args.get(
        "limit",
        5,
        type=int
    )

    limit = max(1, min(limit, 20))

    books = ai_engine.get_book_recommendations(
        user,
        limit
    )

    return jsonify([
        book.to_dict()
        for book in books
    ]), 200


@app.route("/api/ai/message/<int:user_id>", methods=["GET"])
def get_motivational_message(user_id):

    user = User.query.get_or_404(user_id)

    activity = (
        UserActivity.query
        .filter_by(user_id=user_id)
        .order_by(UserActivity.last_activity.desc())
        .first()
    )

    return jsonify({
        "message": ai_engine.get_motivational_message(
            user,
            activity
        )
    }), 200


@app.route("/api/ai/stats/<int:user_id>", methods=["GET"])
def get_user_stats(user_id):
    user = User.query.get_or_404(user_id)
    client_date = request.args.get("client_date", "").strip()
    today = None
    if client_date:
        try:
            today = datetime.strptime(client_date, "%Y-%m-%d").date()
        except ValueError:
            return jsonify({"error": "تاریخ محلی نامعتبر است"}), 400
    return jsonify(ai_engine.get_user_stats(user, today=today)), 200


# ==========================================================
# خلاصه‌سازی کتاب
# ==========================================================



# ==========================================================
# گفت‌وگو درباره کتاب
# ==========================================================

@app.route("/api/ai/books/<int:book_id>/chat", methods=["POST"])
@limiter.limit("15 per minute")
def chat_about_book(book_id):

    book = db.session.get(
        Book,
        book_id
    )

    if not book:
        return jsonify({
            "error": "کتاب پیدا نشد"
        }), 404

    data = request.get_json(silent=True) or {}

    question = str(
        data.get("question", "")
    ).strip()

    history = data.get("history", [])

    if not question or len(question) > 2000:
        return jsonify({
            "error": "پرسش باید بین ۱ تا ۲۰۰۰ نویسه باشد"
        }), 400

    if not isinstance(history, list):
        history = []

    try:

        answer = cloudflare_ai.chat_about_book(
            book,
            question,
            history
        )

        return jsonify({
            "book_id": book.id,
            "answer": answer,
            "grounded_in_library": True
        }), 200

    except Exception as exc:

        app.logger.warning(
            "AI chat failed: %s",
            exc
        )

        return jsonify({
            "error": (
                str(exc)
                if isinstance(exc, RuntimeError)
                else "ارتباط با سرویس هوش مصنوعی برقرار نشد"
            )
        }), 503


# ==========================================================
# نمای کلی کاتالوگ برای دستیار
# ==========================================================

@app.route("/api/ai/library-overview", methods=["GET"])
def ai_library_overview():
    active_books = Book.query.filter(Book.type != "video")
    total = active_books.count()
    summaries = Book.query.filter(
        Book.type != "video",
        Book.summary_pdf_path.isnot(None),
        Book.summary_pdf_path != "",
    ).count()
    categories = db.session.query(
        Book.category, db.func.count(Book.id)
    ).filter(Book.type != "video").group_by(Book.category).all()
    return jsonify({
        "library_name": "کتابخانه شهید بهشتی",
        "school": "مدرسه استعدادهای درخشان شهید بهشتی، ناحیه ۲ شهرری، متوسطه اول",
        "total_books": total,
        "books_with_summary_pdf": summaries,
        "categories": {str(name or "سایر"): int(count) for name, count in categories},
    }), 200


# ==========================================================
# گفت‌وگوی عمومی با دستیار هوشمند
# ==========================================================

@app.route("/api/ai/chat", methods=["POST"])
@limiter.limit("20 per minute")
def chat_with_assistant():
    """General AI chat; optionally accepts book_id for compatible clients."""

    data = request.get_json(silent=True) or {}
    message = str(data.get("message", "")).strip()
    history = data.get("history", [])
    book_id = data.get("book_id")

    if not message or len(message) > 2000:
        return jsonify({"error": "پیام باید بین ۱ تا ۲۰۰۰ نویسه باشد"}), 400
    if not isinstance(history, list):
        return jsonify({"error": "ساختار تاریخچه گفتگو نامعتبر است"}), 400

    safe_history = []
    for item in history[-10:]:
        if not isinstance(item, dict):
            continue
        role, content = item.get("role"), item.get("content")
        if role not in ("user", "assistant") or not isinstance(content, str):
            continue
        content = content.strip()
        if content:
            safe_history.append({"role": role, "content": content[:1200]})

    try:
        if book_id is not None:
            try:
                parsed_book_id = int(book_id)
            except (TypeError, ValueError):
                return jsonify({"error": "شناسه کتاب نامعتبر است"}), 400
            book = db.session.get(Book, parsed_book_id)
            if not book:
                return jsonify({"error": "کتاب پیدا نشد"}), 404
            answer = cloudflare_ai.chat_about_book(book, message, safe_history)
            return jsonify({
                "answer": answer,
                "book_id": book.id,
                "book_title": book.title,
                "grounded_in_library": True,
            }), 200

        # Query the live catalogue on every turn. The AI retrieves relevant
        # book records and their manager-uploaded PDF summaries.
        library_books = Book.query.filter(Book.type != "video").order_by(Book.title.asc()).all()
        answer = cloudflare_ai.chat_general(
            message, safe_history, books=library_books
        )
        return jsonify({
            "answer": answer,
            "book_id": None,
            "grounded_in_library": True,
            "library_book_count": len(library_books),
        }), 200

    except Exception as exc:
        app.logger.warning("General AI chat failed: %s", type(exc).__name__)
        return jsonify({
            "error": (
                str(exc) if isinstance(exc, RuntimeError)
                else "ارتباط با سرویس هوش مصنوعی برقرار نشد"
            )
        }), 503


# ==========================================================
# پیشنهاد هوشمند کتاب
# ==========================================================

@app.route("/api/ai/recommendations/smart/<int:user_id>", methods=["GET"])
@limiter.limit("10 per minute")
def smart_recommendations(user_id):

    user = db.session.get(
        User,
        user_id
    )

    if not user:
        return jsonify({
            "error": "کاربر پیدا نشد"
        }), 404

    books = (
        Book.query
        .filter(Book.type != "video")
        .order_by(
            Book.rating.desc(),
            Book.created_at.desc()
        )
        .limit(70)
        .all()
    )

    activities = (
        UserActivity.query
        .filter_by(user_id=user_id)
        .order_by(UserActivity.last_activity.desc())
        .limit(20)
        .all()
    )

    try:

        raw = cloudflare_ai.recommend(
            user,
            books,
            activities
        )

        match = re.search(
            r"\{.*\}",
            raw,
            re.S
        )

        parsed = (
            json.loads(match.group(0))
            if match
            else {}
        )

        allowed = {
            book.id: book
            for book in books
        }

        output = []

        for item in parsed.get("recommendations", [])[:5]:

            try:
                bid = int(item.get("book_id"))
            except (TypeError, ValueError):
                continue

            if bid in allowed:

                row = allowed[bid].to_dict()

                row["recommendation_reason"] = str(
                    item.get("reason", "")
                )[:300]

                output.append(row)

        if output:
            return jsonify(output), 200

    except Exception as exc:

        app.logger.info(
            "Smart recommendation fallback: %s",
            exc
        )

    fallback = ai_engine.get_book_recommendations(
        user,
        5
    )

    return jsonify([
        book.to_dict()
        for book in fallback
    ]), 200


# ==========================================================
# ۱۴. ثبت فعالیت مطالعه
# ==========================================================

@app.route("/api/ai/activity", methods=["POST"])
@limiter.limit("60 per minute")
def record_activity():
    data = request.get_json(silent=True) or {}
    user_id = data.get("user_id")
    book_id = data.get("book_id")
    action = str(data.get("action", "read"))[:20]
    event_id = str(data.get("event_id", "")).strip()[:64]
    try:
        client_date_raw = str(data.get("activity_date", "")).strip()
        activity_date = datetime.strptime(client_date_raw, "%Y-%m-%d").date() if client_date_raw else datetime.utcnow().date()
    except ValueError:
        return jsonify({"error": "تاریخ فعالیت نامعتبر است"}), 400

    try:
        client_hour = int(data.get("client_hour", datetime.now().hour))
        if client_hour < 0 or client_hour > 23:
            raise ValueError()
    except (TypeError, ValueError):
        return jsonify({"error": "ساعت محلی فعالیت نامعتبر است"}), 400

    if not user_id:
        return jsonify({"error": "کاربر الزامی است"}), 400
    try:
        user_id = int(user_id)
        if "seconds" in data:
            seconds = int(data.get("seconds", 0))
        else:
            seconds = int(data.get("minutes", 0)) * 60
        if seconds < 0 or seconds > 900:
            raise ValueError()
    except (ValueError, TypeError):
        return jsonify({"error": "مدت هر ثبت باید بین صفر تا ۹۰۰ ثانیه باشد"}), 400

    if not db.session.get(User, user_id):
        return jsonify({"error": "کاربر پیدا نشد"}), 404
    if book_id is not None:
        try:
            book_id = int(book_id)
        except (TypeError, ValueError):
            return jsonify({"error": "شناسه کتاب نامعتبر است"}), 400
        if not db.session.get(Book, book_id):
            return jsonify({"error": "کتاب پیدا نشد"}), 404

    # Idempotency: the same timer slice must never be credited twice.
    if event_id and db.session.get(ActivityEvent, event_id):
        return jsonify({"message": "این بازه قبلاً ثبت شده است", "duplicate": True}), 200

    now = datetime.utcnow()
    activity = (
        UserActivity.query.filter_by(user_id=user_id, book_id=book_id, activity_date=activity_date)
        .order_by(UserActivity.last_activity.desc()).first()
    )
    latest = UserActivity.query.filter_by(user_id=user_id).order_by(UserActivity.last_activity.desc()).first()

    if activity:
        activity.reading_seconds = max(0, activity.reading_seconds or 0) + seconds
        activity.minutes_read = activity.reading_seconds // 60
        activity.action = action
        activity.local_hour = client_hour
        activity.last_activity = now
    else:
        streak = 1
        latest_date = latest.activity_date if latest and latest.activity_date else (latest.last_activity.date() if latest else None)
        if latest_date == activity_date:
            streak = max(1, latest.current_streak or 1)
        elif latest_date == (activity_date - timedelta(days=1)):
            streak = max(1, latest.current_streak or 1) + 1
        activity = UserActivity(
            user_id=user_id, book_id=book_id, action=action,
            minutes_read=seconds // 60, reading_seconds=seconds,
            activity_date=activity_date, local_hour=client_hour,
            current_streak=streak, last_activity=now,
        )
        db.session.add(activity)

    if event_id:
        db.session.add(ActivityEvent(event_id=event_id, user_id=user_id, created_at=now))
    db.session.commit()
    return jsonify({
        "message": "زمان مطالعه ثبت شد",
        "seconds_added": seconds,
        "total_seconds_for_day_and_book": activity.reading_seconds,
        "streak": activity.current_streak,
    }), 201


@app.route("/api/reading/progress", methods=["POST"])
@limiter.limit("60 per minute")
def save_server_reading_progress():
    data = request.get_json(silent=True) or {}
    try:
        user_id = int(data.get("user_id"))
        book_id = int(data.get("book_id"))
        page = max(1, int(data.get("current_page", 1)))
        total_pages = max(0, int(data.get("total_pages", 0)))
    except (TypeError, ValueError):
        return jsonify({"error": "اطلاعات پیشرفت مطالعه نامعتبر است"}), 400
    if not db.session.get(User, user_id) or not db.session.get(Book, book_id):
        return jsonify({"error": "کاربر یا کتاب پیدا نشد"}), 404
    item = UserBookProgress.query.filter_by(user_id=user_id, book_id=book_id).first()
    completed = total_pages > 0 and page >= total_pages
    if item is None:
        item = UserBookProgress(user_id=user_id, book_id=book_id)
        db.session.add(item)
    item.current_page = page
    item.total_pages = total_pages
    item.is_completed = bool(item.is_completed or completed)
    item.updated_at = datetime.utcnow()
    db.session.commit()
    return jsonify({"message": "پیشرفت ذخیره شد", "is_completed": item.is_completed}), 200


# ==========================================================
# پنل وب کتابدار
# ==========================================================

@app.route("/admin/login", methods=["GET", "POST"])
@limiter.limit("5 per minute", methods=["POST"])
def admin_login():
    if session.get("admin_authenticated"):
        return redirect(url_for("admin_dashboard"))
    if request.method == "POST":
        if not _valid_admin_csrf():
            flash("درخواست نامعتبر است؛ صفحه را تازه‌سازی کنید.", "error")
            return render_template("admin_login.html"), 400
        username = str(request.form.get("username", "")).strip()
        password = str(request.form.get("password", ""))
        expected_username = os.getenv("ADMIN_USERNAME", "Admin").strip()
        if not os.getenv("ADMIN_PASSWORD", "").strip() and not os.getenv("ADMIN_PASSWORD_HASH", "").strip():
            flash("رمز مدیر روی سرور تنظیم نشده است. متغیر ADMIN_PASSWORD یا ADMIN_PASSWORD_HASH را تنظیم کنید.", "error")
        elif hmac.compare_digest(username, expected_username) and _is_admin_password_valid(password):
            session.clear()
            session.permanent = True
            session["admin_authenticated"] = True
            session["admin_username"] = expected_username
            session["_admin_csrf_token"] = secrets.token_urlsafe(32)
            return redirect(url_for("admin_dashboard"))
        else:
            flash("نام کاربری یا رمز عبور صحیح نیست.", "error")
    return render_template("admin_login.html")


@app.route("/admin/logout", methods=["POST"])
@admin_web_required
def admin_logout():
    if not _valid_admin_csrf():
        abort(400)
    session.clear()
    return redirect(url_for("admin_login"))


@app.route("/admin")
@admin_web_required
def admin_dashboard():
    users = User.query.order_by(User.created_at.desc()).all()
    books = Book.query.filter(Book.type != "video").order_by(Book.created_at.desc()).all()

    activity_rows = db.session.query(
        UserActivity.user_id,
        func.coalesce(func.sum(UserActivity.reading_seconds), 0).label("total_seconds"),
        func.max(UserActivity.last_activity).label("last_activity"),
        func.count(UserActivity.id).label("activity_count"),
    ).group_by(UserActivity.user_id).all()
    activity_by_user = {row.user_id: row for row in activity_rows}

    progress_rows = (
        db.session.query(UserBookProgress, Book)
        .join(Book, Book.id == UserBookProgress.book_id)
        .order_by(UserBookProgress.updated_at.desc())
        .all()
    )
    progress_by_user = {}
    for progress, book in progress_rows:
        progress_by_user.setdefault(progress.user_id, []).append({
            "title": book.title,
            "current_page": progress.current_page,
            "total_pages": progress.total_pages,
            "is_completed": progress.is_completed,
            "updated_at": progress.updated_at,
        })

    reading_rows = db.session.query(
        UserActivity.user_id,
        UserActivity.book_id,
        func.coalesce(func.sum(UserActivity.reading_seconds), 0).label("seconds"),
    ).group_by(UserActivity.user_id, UserActivity.book_id).all()
    book_map = {book.id: book.title for book in books}
    reading_by_user = {}
    for row in reading_rows:
        reading_by_user.setdefault(row.user_id, []).append({
            "title": book_map.get(row.book_id, "مطالعه عمومی"),
            "seconds": int(row.seconds or 0),
        })

    user_rows = []
    for user in users:
        activity = activity_by_user.get(user.id)
        user_rows.append({
            "user": user,
            "total_seconds": int(activity.total_seconds or 0) if activity else 0,
            "last_activity": activity.last_activity if activity else None,
            "activities": reading_by_user.get(user.id, []),
            "progress": progress_by_user.get(user.id, []),
        })

    total_seconds = sum(row["total_seconds"] for row in user_rows)
    return render_template(
        "admin_dashboard.html",
        users=user_rows,
        books=books,
        user_count=len(users),
        book_count=len(books),
        total_seconds=total_seconds,
        admin_username=session.get("admin_username", "Admin"),
    )


def _save_admin_cover(uploaded):
    if not uploaded or not uploaded.filename:
        return None, None
    if not allowed_image(uploaded.filename) or not valid_image_signature(uploaded):
        raise ValueError("فایل کاور باید تصویر معتبر JPG، PNG یا WEBP باشد")
    ext = uploaded.filename.rsplit(".", 1)[-1].lower()
    filename = f"{uuid.uuid4().hex}.{ext}"
    path = os.path.join(UPLOAD_FOLDER, "covers", filename)
    uploaded.save(path)
    return path, f"/api/covers/{filename}"


def _extract_pdf_text(path, max_pages=500, max_chars=500000):
    try:
        from pypdf import PdfReader
        reader = PdfReader(path, strict=False)
        chunks = []
        total = 0
        for page in reader.pages[:max_pages]:
            chunk = (page.extract_text() or "").strip()
            if chunk:
                chunks.append(chunk)
                total += len(chunk)
            if total >= max_chars:
                break
        return "\n\n".join(chunks)[:max_chars]
    except Exception as exc:
        app.logger.warning("PDF text extraction failed for %s: %s", os.path.basename(path), type(exc).__name__)
        return ""


@app.route("/admin/books/create", methods=["POST"])
@admin_web_required
def admin_create_book():
    if not _valid_admin_csrf():
        abort(400)
    title = str(request.form.get("title", "")).strip()
    author = str(request.form.get("author", "")).strip()
    description = str(request.form.get("description", "")).strip()
    category = str(request.form.get("category", "")).strip()
    language = request.form.get("language", "fa").strip().lower()
    level = str(request.form.get("level", "")).strip() or None
    book_type = request.form.get("book_type", "pdf").strip().lower()
    if not title or len(title) > 200:
        flash("عنوان کتاب الزامی است و باید کمتر از ۲۰۰ نویسه باشد.", "error")
        return redirect(url_for("admin_dashboard"))
    if language not in {"fa", "en"} or book_type not in {"pdf", "audio"}:
        flash("نوع یا زبان کتاب نامعتبر است.", "error")
        return redirect(url_for("admin_dashboard"))

    created_paths = []
    try:
        cover_path, cover_url = _save_admin_cover(request.files.get("cover"))
        if cover_path:
            created_paths.append(cover_path)

        if book_type == "pdf":
            uploaded = request.files.get("book_file")
            if not uploaded or not uploaded.filename:
                raise ValueError("فایل PDF کتاب متنی را انتخاب کنید.")
            extension = uploaded.filename.rsplit(".", 1)[-1].lower()
            if extension != "pdf" or not valid_media_signature(uploaded, "pdf"):
                raise ValueError("فایل کتاب باید PDF معتبر باشد.")
            filename = f"{uuid.uuid4().hex}_{secure_filename(uploaded.filename)}"
            file_path = os.path.join(UPLOAD_FOLDER, "books", filename)
            uploaded.save(file_path)
            created_paths.append(file_path)
            file_size = os.path.getsize(file_path)
            book = Book(
                title=title, author=author, description=description,
                extracted_text=_extract_pdf_text(file_path),
                cover_url=cover_url, cover_path=cover_path,
                file_url=f"/api/download/books/{filename}", file_path=file_path,
                file_size=file_size, type="pdf", category=category,
                language=language, level=level,
            )
            db.session.add(book)
            db.session.flush()

            summary_file = request.files.get("summary_file")
            if summary_file and summary_file.filename:
                if not valid_media_signature(summary_file, "pdf") or not summary_file.filename.lower().endswith(".pdf"):
                    raise ValueError("فایل خلاصه باید PDF معتبر باشد.")
                summary_name = f"book_{book.id}_{uuid.uuid4().hex}.pdf"
                summary_path = os.path.join(UPLOAD_FOLDER, "summaries", summary_name)
                summary_file.save(summary_path)
                created_paths.append(summary_path)
                book.summary_pdf_path = summary_path
                book.summary_text = _extract_pdf_text(summary_path, max_pages=120, max_chars=100000)
            db.session.commit()
            flash(f"کتاب متنی «{title}» با موفقیت اضافه شد.", "success")

        else:
            audio_files = [f for f in request.files.getlist("audio_files") if f and f.filename]
            if not audio_files:
                raise ValueError("حداقل یک فایل صوتی برای کتاب انتخاب کنید.")
            book = Book(
                title=title, author=author, description=description,
                cover_url=cover_url, cover_path=cover_path,
                file_url=None, file_path=None, file_size=0,
                type="audio", category=category or "کتاب صوتی",
                language=language, level=level,
            )
            db.session.add(book)
            db.session.flush()
            total_size = 0
            allowed_audio = {"mp3", "wav", "ogg"}
            for index, audio_file in enumerate(audio_files, start=1):
                extension = audio_file.filename.rsplit(".", 1)[-1].lower() if "." in audio_file.filename else ""
                if extension not in allowed_audio or not valid_media_signature(audio_file, extension):
                    raise ValueError(f"فرمت فایل صوتی قسمت {index} معتبر نیست؛ MP3، WAV یا OGG مجاز است.")
                safe_name = secure_filename(audio_file.filename) or f"episode_{index}.{extension}"
                filename = f"{uuid.uuid4().hex}_{safe_name}"
                file_path = os.path.join(UPLOAD_FOLDER, "audio", filename)
                audio_file.save(file_path)
                created_paths.append(file_path)
                size = os.path.getsize(file_path)
                total_size += size
                episode = AudioEpisode(
                    book_id=book.id, episode_number=index,
                    title=f"قسمت {index}", description="",
                    file_url=f"/api/audio-episodes/pending/file", file_path=file_path,
                    file_size=size, duration_seconds=0,
                )
                db.session.add(episode)
                db.session.flush()
                episode.file_url = f"/api/audio-episodes/{episode.id}/file"
            book.file_size = total_size
            db.session.commit()
            flash(f"کتاب صوتی «{title}» با {len(audio_files)} قسمت اضافه شد.", "success")
    except ValueError as exc:
        db.session.rollback()
        for path in created_paths:
            try:
                if os.path.isfile(path): os.remove(path)
            except OSError:
                app.logger.warning("Could not clean failed admin upload: %s", path)
        flash(str(exc), "error")
    except Exception:
        db.session.rollback()
        for path in created_paths:
            try:
                if os.path.isfile(path): os.remove(path)
            except OSError:
                app.logger.warning("Could not clean failed admin upload: %s", path)
        app.logger.exception("Admin book creation failed")
        flash("خطا در ثبت کتاب. گزارش خطا در لاگ سرور ثبت شد.", "error")
    return redirect(url_for("admin_dashboard"))


@app.route("/admin/books/<int:book_id>/summary", methods=["POST"])
@admin_web_required
def admin_upload_summary(book_id):
    if not _valid_admin_csrf():
        abort(400)
    book = Book.query.get_or_404(book_id)
    if book.type != "pdf":
        flash("برای کتاب صوتی خلاصه لازم نیست و امکان افزودن آن وجود ندارد.", "error")
        return redirect(url_for("admin_dashboard"))
    uploaded = request.files.get("summary_file")
    if not uploaded or not uploaded.filename:
        flash("فایل خلاصه را انتخاب کنید.", "error")
        return redirect(url_for("admin_dashboard"))
    if not uploaded.filename.lower().endswith(".pdf") or not valid_media_signature(uploaded, "pdf"):
        flash("فایل خلاصه باید PDF معتبر باشد.", "error")
        return redirect(url_for("admin_dashboard"))
    name = f"book_{book.id}_{uuid.uuid4().hex}.pdf"
    path = os.path.join(UPLOAD_FOLDER, "summaries", name)
    uploaded.save(path)
    old_path = book.summary_pdf_path
    book.summary_pdf_path = path
    book.summary_text = _extract_pdf_text(path, max_pages=120, max_chars=100000)
    db.session.commit()
    if old_path and os.path.isfile(old_path):
        try: os.remove(old_path)
        except OSError: app.logger.warning("Could not remove replaced summary %s", old_path)
    flash(f"خلاصه کتاب «{book.title}» ثبت شد.", "success")
    return redirect(url_for("admin_dashboard"))


# ==========================================================
# خطای ۴۰۴
# ==========================================================

@app.errorhandler(404)
def not_found(_e):

    if request.path.startswith("/api/"):
        return jsonify({
            "error": "not found"
        }), 404

    try:
        return render_template("404.html"), 404

    except Exception:
        return "صفحه مورد نظر یافت نشد", 404


# ==========================================================
# مدیریت خطاهای عمومی API
# ==========================================================

@app.errorhandler(413)
def request_entity_too_large(_e):

    return jsonify({
        "error": "حجم فایل ارسالی بیش از حد مجاز است"
    }), 413


# ==========================================================
# اجرای مستقیم
# ==========================================================

if __name__ == "__main__":

    app.run(
        host="0.0.0.0",
        port=int(os.getenv("PORT", "5000")),
        debug=False
    )
