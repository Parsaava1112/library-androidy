
import os
from pathlib import Path
from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent

load_dotenv(BASE_DIR / ".env")

UPLOAD_FOLDER = Path(
    os.getenv("UPLOAD_FOLDER", str(BASE_DIR / "uploads"))
)

if not UPLOAD_FOLDER.is_absolute():
    UPLOAD_FOLDER = BASE_DIR / UPLOAD_FOLDER

UPLOAD_FOLDER.mkdir(parents=True, exist_ok=True)

DB_FOLDER = BASE_DIR / "db"
DB_FOLDER.mkdir(parents=True, exist_ok=True)

raw_database_uri = os.getenv(
    "DATABASE_URI",
    "sqlite:///db/library.db"
)

# تبدیل مسیر نسبی SQLite به مسیر مطلق
if raw_database_uri.startswith("sqlite:///") and not raw_database_uri.startswith("sqlite:////"):
    relative_db_path = raw_database_uri[len("sqlite:///"):]
    absolute_db_path = (BASE_DIR / relative_db_path).resolve()
    absolute_db_path.parent.mkdir(parents=True, exist_ok=True)
    DATABASE_URI = f"sqlite:///{absolute_db_path.as_posix()}"

elif raw_database_uri.startswith("sqlite:////"):
    absolute_db_path = Path(raw_database_uri[len("sqlite:///"):])
    absolute_db_path.parent.mkdir(parents=True, exist_ok=True)
    DATABASE_URI = raw_database_uri

else:
    DATABASE_URI = raw_database_uri

ALLOWED_EXTENSIONS = {
    "pdf",
    "mp3",
    "wav",
    "ogg"
}

MAX_CONTENT_LENGTH = int(
    os.getenv(
        "MAX_CONTENT_LENGTH",
        str(500 * 1024 * 1024)
    )
)
