# -*- coding: utf-8 -*-
"""
ورود گروهی کتاب‌های PDF فارسی/انگلیسی و کتاب‌های صوتی چندقسمتی فارسی

روش استفاده:
1) این فایل را کنار app.py در پوشه backend قرار بده.
2) فایل‌های PDF را در backend/assets/books بگذار.
   (می‌توانی داخل زیرپوشه هم بگذاری، مثلاً books/english/did.pdf)
3) فایل‌های صوتی فارسی را در backend/assets/audio بگذار.
   (می‌توانی داخل زیرپوشه هم بگذاری، مثلاً audio/12/1.mp3)
4) تصویر جلدها را در backend/assets/covers بگذار.
5) MEDIA_LIST را با اطلاعات کتاب‌ها پر کن.
6) از داخل پوشه backend اجرا کن:
   python import_library_media.py

این اسکریپت اطلاعات قبلی دیتابیس را پاک نمی‌کند.
هر کتاب در یک تراکنش مستقل ثبت می‌شود.
"""

from __future__ import annotations

import sys
import uuid
import shutil
import traceback

from pathlib import Path
from typing import Any


BASE_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(BASE_DIR))

ASSETS_DIR = BASE_DIR / "assets"
ASSET_BOOKS_DIR = ASSETS_DIR / "books"
ASSET_AUDIO_DIR = ASSETS_DIR / "audio"
ASSET_COVERS_DIR = ASSETS_DIR / "covers"


# ==========================================================
# فهرست کتاب‌ها
# ==========================================================

MEDIA_LIST: list[dict[str, Any]] = [
    {
        "title": "What Did You Do Yesterday?",
        "author": "Jacqueline Martin",
        "description": "A fantasy book for students.",
        "type": "pdf",
        "language": "en",
        "category": "کتاب",
        "level": "intermediate",
        "file": "did.pdf",
        "cover": "1.jfif",
    },
    {
        "title": "Eat that frog!",
        "author": "brian tracy",
        "description": "A fantasy book for students.",
        "type": "pdf",
        "language": "en",
        "category": "کتاب",
        "level": "intermediate",
        "file": "frog.pdf",
        "cover": "5.jfif",
    },
    {
        "title": "Dune",
        "author": "Frank Herbert",
        "description": "A fantasy book for students.",
        "type": "pdf",
        "language": "en",
        "category": "کتاب",
        "level": "intermediate",
        "file": "dune.pdf",
        "cover": "3.jfif",
    },
    {
        "title": "Red roses",
        "author": "christine lindop",
        "description": "A fantasy book for students.",
        "type": "pdf",
        "language": "en",
        "category": "کتاب",
        "level": "intermediate",
        "file": "red.pdf",
        "cover": "4.jfif",
    },
    {
        "title": "under the bridge",
        "author": "lynda edwards",
        "description": "A fantasy book for students.",
        "type": "pdf",
        "language": "en",
        "category": "کتاب",
        "level": "intermediate",
        "file": "un.pdf",
        "cover": "9.jfif",
    },
    {
        "title": "دوازده ستون موفقیت",
        "author": "جیم ران",
        "description": "کتاب زیبا برای موفقیت",
        "type": "pdf",
        "language": "fa",
        "category": "کتاب",
        "file": "12.pdf",
        "cover": "2.jfif",
    },
    {
        "title": "صبح جادویی",
        "author": "هال الرود",
        "description": "کتاب زیبا برای موفقیت",
        "type": "pdf",
        "language": "fa",
        "category": "کتاب",
        "file": "morn.pdf",
        "cover": "6.jfif",
    },
    {
        "title": "بنویس تا اتفاق بیافتد",
        "author": "هنریت کلاوسر",
        "description": "کتاب زیبا برای موفقیت",
        "type": "pdf",
        "language": "fa",
        "category": "کتاب",
        "file": "wr.pdf",
        "cover": "10.jfif",
    },
    {
        "title": "شاهزاده و گدا",
        "author": "مارک تواین",
        "description": "کتاب زیبا برای موفقیت",
        "type": "pdf",
        "language": "fa",
        "category": "کتاب",
        "file": "sh.pdf",
        "cover": "8.jfif",
    },
    {
        "title": "مغازه جادویی",
        "author": "جیمز آردوتی",
        "description": "کتاب زیبا برای موفقیت",
        "type": "pdf",
        "language": "fa",
        "category": "کتاب",
        "file": "rom.pdf",
        "cover": "7.jfif",
    },
    {
        "title": "دوازده ستون موفقیت",
        "author": "جیم ران",
        "description": "کتاب صوتی برای موفقیت",
        "type": "audio",
        "language": "fa",
        "category": "کتاب صوتی",
        "cover": "11.jfif",
        "episodes": [
            {"file": "/12/1.mp3", "title": "قسمت اول", "episode_number": 1, "duration_seconds": 1800},
            {"file": "/12/2.mp3", "title": "قسمت دوم", "episode_number": 2, "duration_seconds": 2100},
            {"file": "/12/3.mp3", "title": "قسمت سوم", "episode_number": 3, "duration_seconds": 1600},
            {"file": "/12/4.mp3", "title": "قسمت چهارم", "episode_number": 4, "duration_seconds": 1900},
        ],
    },
    {
        "title": "غزلیات مولانا",
        "author": "مولانا",
        "description": "کتاب صوتی برای موفقیت",
        "type": "audio",
        "language": "fa",
        "category": "کتاب صوتی",
        "cover": "12.jfif",
        "episodes": [
            {"file": "/La/1.mp3",  "title": "قسمت اول",           "episode_number": 1,  "duration_seconds": 1800},
            {"file": "/La/2.mp3",  "title": "قسمت دوم",           "episode_number": 2,  "duration_seconds": 2100},
            {"file": "/La/3.mp3",  "title": "قسمت سوم",           "episode_number": 3,  "duration_seconds": 1600},
            {"file": "/La/4.mp3",  "title": "قسمت چهارم",         "episode_number": 4,  "duration_seconds": 1900},
            {"file": "/La/5.mp3",  "title": "قسمت پنجم",          "episode_number": 5,  "duration_seconds": 1900},
            {"file": "/La/6.mp3",  "title": "قسمت ششم",           "episode_number": 6,  "duration_seconds": 1900},
            {"file": "/La/7.mp3",  "title": "قسمت هفتم",          "episode_number": 7,  "duration_seconds": 1900},
            {"file": "/La/8.mp3",  "title": "قسمت هشتم",          "episode_number": 8,  "duration_seconds": 1900},
            {"file": "/La/9.mp3",  "title": "قسمت نهم",           "episode_number": 9,  "duration_seconds": 1900},
            {"file": "/La/10.mp3", "title": "قسمت دهم",           "episode_number": 10, "duration_seconds": 1900},
            {"file": "/La/11.mp3", "title": "قسمت یازدهم",        "episode_number": 11, "duration_seconds": 1900},
            {"file": "/La/12.mp3", "title": "قسمت دوازدهم",       "episode_number": 12, "duration_seconds": 1900},
            {"file": "/La/13.mp3", "title": "قسمت سیزدهم",        "episode_number": 13, "duration_seconds": 1900},
            {"file": "/La/14.mp3", "title": "قسمت چهاردهم",       "episode_number": 14, "duration_seconds": 1900},
            {"file": "/La/15.mp3", "title": "قسمت پانزدهم",       "episode_number": 15, "duration_seconds": 1900},
            {"file": "/La/16.mp3", "title": "قسمت شانزدهم",       "episode_number": 16, "duration_seconds": 1900},
            {"file": "/La/17.mp3", "title": "قسمت هفدهم",         "episode_number": 17, "duration_seconds": 1900},
            {"file": "/La/18.mp3", "title": "قسمت هجدهم",         "episode_number": 18, "duration_seconds": 1900},
            {"file": "/La/19.mp3", "title": "قسمت نوزدهم",        "episode_number": 19, "duration_seconds": 1900},
            {"file": "/La/20.mp3", "title": "قسمت بیستم",         "episode_number": 20, "duration_seconds": 1900},
            {"file": "/La/21.mp3", "title": "قسمت بیست و یکم",    "episode_number": 21, "duration_seconds": 1900},
            {"file": "/La/22.mp3", "title": "قسمت بیست و دوم",    "episode_number": 22, "duration_seconds": 1900},
        ],
    },
    {
        "title": "اثر مرکب",
        "author": "دارن هاردی",
        "description": "کتاب صوتی برای موفقیت",
        "type": "audio",
        "language": "fa",
        "category": "کتاب صوتی",
        "cover": "13.jfif",
        "episodes": [
            {"file": "/mo/1.mp3", "title": "قسمت اول",   "episode_number": 1, "duration_seconds": 1800},
            {"file": "/mo/2.mp3", "title": "قسمت دوم",   "episode_number": 2, "duration_seconds": 2100},
            {"file": "/mo/3.mp3", "title": "قسمت سوم",   "episode_number": 3, "duration_seconds": 1600},
            {"file": "/mo/4.mp3", "title": "قسمت چهارم", "episode_number": 4, "duration_seconds": 1900},
            {"file": "/mo/5.mp3", "title": "قسمت پنجم",  "episode_number": 5, "duration_seconds": 1900},
            {"file": "/mo/6.mp3", "title": "قسمت ششم",   "episode_number": 6, "duration_seconds": 1900},
            {"file": "/mo/7.mp3", "title": "قسمت هفتم",  "episode_number": 7, "duration_seconds": 1900},
        ],
    },
    {
        "title": "بنویس تا اتفاق بیافتاد",
        "author": "هنریت کلاوسر",
        "description": "کتاب صوتی برای موفقیت",
        "type": "audio",
        "language": "fa",
        "category": "کتاب صوتی",
        "cover": "14.jfif",
        "episodes": [
            {"file": "/wr/1.mp3",  "title": "قسمت اول",       "episode_number": 1,  "duration_seconds": 1800},
            {"file": "/wr/2.mp3",  "title": "قسمت دوم",       "episode_number": 2,  "duration_seconds": 2100},
            {"file": "/wr/3.mp3",  "title": "قسمت سوم",       "episode_number": 3,  "duration_seconds": 1600},
            {"file": "/wr/4.mp3",  "title": "قسمت چهارم",     "episode_number": 4,  "duration_seconds": 1900},
            {"file": "/wr/5.mp3",  "title": "قسمت پنجم",      "episode_number": 5,  "duration_seconds": 1900},
            {"file": "/wr/6.mp3",  "title": "قسمت ششم",       "episode_number": 6,  "duration_seconds": 1900},
            {"file": "/wr/7.mp3",  "title": "قسمت هفتم",      "episode_number": 7,  "duration_seconds": 1900},
            {"file": "/wr/8.mp3",  "title": "قسمت هشتم",      "episode_number": 8,  "duration_seconds": 1900},
            {"file": "/wr/9.mp3",  "title": "قسمت نهم",       "episode_number": 9,  "duration_seconds": 1900},
            {"file": "/wr/10.mp3", "title": "قسمت دهم",       "episode_number": 10, "duration_seconds": 1900},
            {"file": "/wr/11.mp3", "title": "قسمت یازدهم",    "episode_number": 11, "duration_seconds": 1900},
            {"file": "/wr/12.mp3", "title": "قسمت دوازدهم",   "episode_number": 12, "duration_seconds": 1900},
            {"file": "/wr/13.mp3", "title": "قسمت سیزدهم",    "episode_number": 13, "duration_seconds": 1900},
        ],
    },
    {
        "title": "مغازه جادویی",
        "author": "جیمز آردوتی",
        "description": "کتاب صوتی برای موفقیت",
        "type": "audio",
        "language": "fa",
        "category": "کتاب صوتی",
        "cover": "15.jfif",
        "episodes": [
            {"file": "/ro/1.mp3",  "title": "قسمت اول",       "episode_number": 1,  "duration_seconds": 1800},
            {"file": "/ro/2.mp3",  "title": "قسمت دوم",       "episode_number": 2,  "duration_seconds": 2100},
            {"file": "/ro/3.mp3",  "title": "قسمت سوم",       "episode_number": 3,  "duration_seconds": 1600},
            {"file": "/ro/4.mp3",  "title": "قسمت چهارم",     "episode_number": 4,  "duration_seconds": 1900},
            {"file": "/ro/5.mp3",  "title": "قسمت پنجم",      "episode_number": 5,  "duration_seconds": 1900},
            {"file": "/ro/6.mp3",  "title": "قسمت ششم",       "episode_number": 6,  "duration_seconds": 1900},
            {"file": "/ro/7.mp3",  "title": "قسمت هفتم",      "episode_number": 7,  "duration_seconds": 1900},
            {"file": "/ro/8.mp3",  "title": "قسمت هشتم",      "episode_number": 8,  "duration_seconds": 1900},
            {"file": "/ro/9.mp3",  "title": "قسمت نهم",       "episode_number": 9,  "duration_seconds": 1900},
            {"file": "/ro/10.mp3", "title": "قسمت دهم",       "episode_number": 10, "duration_seconds": 1900},
            {"file": "/ro/11.mp3", "title": "قسمت یازدهم",    "episode_number": 11, "duration_seconds": 1900},
        ],
    },
    {
        "title": "کتاب عاشورا",
        "author": "علی صفایی",
        "description": "کتاب صوتی برای موفقیت",
        "type": "audio",
        "language": "fa",
        "category": "کتاب صوتی",
        "cover": "16.jfif",
        "episodes": [
            {"file": "/sh/1.mp3", "title": "قسمت اول",   "episode_number": 1, "duration_seconds": 1800},
            {"file": "/sh/2.mp3", "title": "قسمت دوم",   "episode_number": 2, "duration_seconds": 2100},
            {"file": "/sh/3.mp3", "title": "قسمت سوم",   "episode_number": 3, "duration_seconds": 1600},
            {"file": "/sh/4.mp3", "title": "قسمت چهارم", "episode_number": 4, "duration_seconds": 1900},
            {"file": "/sh/5.mp3", "title": "قسمت پنجم",  "episode_number": 5, "duration_seconds": 1900},
        ],
    },
    {
        "title": "شاهزاده و گدا",
        "author": "مارک تواین",
        "description": "کتاب صوتی برای موفقیت",
        "type": "audio",
        "language": "fa",
        "category": "کتاب صوتی",
        "cover": "17.jfif",
        "episodes": [
            {"file": "/sa/1.mp3", "title": "قسمت اول",   "episode_number": 1, "duration_seconds": 1800},
            {"file": "/sa/2.mp3", "title": "قسمت دوم",   "episode_number": 2, "duration_seconds": 2100},
            {"file": "/sa/3.mp3", "title": "قسمت سوم",   "episode_number": 3, "duration_seconds": 1600},
            {"file": "/sa/4.mp3", "title": "قسمت چهارم", "episode_number": 4, "duration_seconds": 1900},
            {"file": "/sa/5.mp3", "title": "قسمت پنجم",  "episode_number": 5, "duration_seconds": 1900},
            {"file": "/sa/6.mp3", "title": "قسمت ششم",   "episode_number": 6, "duration_seconds": 1900},
            {"file": "/sa/7.mp3", "title": "قسمت هفتم",  "episode_number": 7, "duration_seconds": 1900},
            {"file": "/sa/8.mp3", "title": "قسمت هشتم",  "episode_number": 8, "duration_seconds": 1900},
        ],
    },
]


# ==========================================================
# تنظیمات فایل‌ها
# ==========================================================

ALLOWED_AUDIO_EXTENSIONS = {".mp3", ".wav", ".ogg"}
ALLOWED_COVER_EXTENSIONS = {".jpg", ".jpeg", ".jfif", ".png", ".webp"}
ALLOWED_PDF_LANGUAGES = {"fa", "en"}


# ==========================================================
# توابع عمومی
# ==========================================================

def as_text(value: Any, default: str = "") -> str:
    if value is None:
        return default
    return str(value).strip()


def validate_media_path(filename: Any) -> str:
    """
    اعتبارسنجی نام فایل یا مسیر نسبی داخل پوشه assets.

    می‌پذیرد:
    - نام ساده:  "1.mp3" ، "did.pdf"
    - مسیر نسبی: "12/1.mp3" ، "books/english/did.pdf"
    - مسیر با اسلش ابتدایی (نسبی در نظر گرفته می‌شود): "/12/1.mp3"

    رد می‌کند:
    - رشته خالی
    - backslash
    - هر بخش خالی، "." یا ".."
    - مسیر مطلق بعد از حذف اسلش ابتدایی (مثل "//etc/passwd")
    - هر بخش حاوی ":" (برای جلوگیری از مسیرهای درایو در ویندوز)
    """
    value = as_text(filename)

    if not value:
        raise ValueError("نام فایل مشخص نشده است.")

    # اسلش ابتدایی را حذف کن (به عنوان نسبی از پوشه assets در نظر گرفته می‌شود)
    if value.startswith("/"):
        value = value[1:]

    if not value:
        raise ValueError("مسیر فایل نامعتبر است.")

    if "\\" in value:
        raise ValueError(f"مسیر فایل نامعتبر است (backslash): {value}")

    parts = value.split("/")

    for part in parts:
        if not part or part in {".", ".."}:
            raise ValueError(f"مسیر فایل نامعتبر است: {value}")
        if ":" in part:
            raise ValueError(f"مسیر فایل نامعتبر است: {value}")

    return value


def _is_within(base: Path, target: Path) -> bool:
    """بررسی امنیتی: آیا مسیر target داخل پوشه base است؟"""
    try:
        target.resolve().relative_to(base.resolve())
        return True
    except (ValueError, OSError):
        return False


def find_file(folder: Path, filename: Any) -> Path | None:
    """
    جستجوی فایل بر اساس مسیر نسبی داخل folder.
    از نام ساده و زیرپوشه پشتیبانی می‌کند.
    جستجو در هر بخش مسیر case-insensitive است.

    مثال:
        find_file(ASSET_AUDIO_DIR, "/12/1.mp3")
        -> assets/audio/12/1.mp3

        find_file(ASSET_AUDIO_DIR, "1.mp3")
        -> assets/audio/1.mp3

        find_file(ASSET_BOOKS_DIR, "english/did.pdf")
        -> assets/books/english/did.pdf
    """
    relative_path = validate_media_path(filename)

    if not folder.is_dir():
        return None

    parts = relative_path.split("/")
    folder_resolved = folder.resolve()

    # 1) تلاش مستقیم
    direct = folder.joinpath(*parts)
    if direct.is_file() and _is_within(folder_resolved, direct):
        return direct

    # 2) جستجوی case-insensitive در هر بخش
    current = folder
    for part in parts:
        if not current.is_dir():
            return None

        wanted = part.casefold()
        found = None

        try:
            for candidate in current.iterdir():
                if candidate.name.casefold() == wanted:
                    found = candidate
                    break
        except OSError:
            return None

        if found is None:
            return None

        current = found

    if current.is_file() and _is_within(folder_resolved, current):
        return current

    return None


# ==========================================================
# اعتبارسنجی PDF
# ==========================================================

def validate_pdf_file(path: Path) -> None:
    if path.suffix.lower() != ".pdf":
        raise ValueError(f"فایل کتاب باید PDF باشد: {path.name}")

    if path.stat().st_size <= 0:
        raise ValueError(f"فایل PDF خالی است: {path.name}")

    with path.open("rb") as file_obj:
        signature = file_obj.read(8)

    if not signature.startswith(b"%PDF-"):
        raise ValueError(f"محتوای فایل با فرمت PDF مطابقت ندارد: {path.name}")


# ==========================================================
# اعتبارسنجی صوت
# ==========================================================

def validate_audio_file(path: Path) -> None:
    extension = path.suffix.lower()

    if extension not in ALLOWED_AUDIO_EXTENSIONS:
        raise ValueError(
            f"فرمت صوتی پشتیبانی نمی‌شود: {path.name}؛ "
            "فرمت‌های مجاز MP3، WAV و OGG هستند."
        )

    if path.stat().st_size <= 0:
        raise ValueError(f"فایل صوتی خالی است: {path.name}")

    with path.open("rb") as file_obj:
        header = file_obj.read(16)

    valid = False

    if extension == ".mp3":
        valid = header.startswith(b"ID3") or (
            len(header) >= 2
            and header[0] == 0xFF
            and (header[1] & 0xE0) == 0xE0
        )
    elif extension == ".wav":
        valid = (
            len(header) >= 12
            and header[:4] == b"RIFF"
            and header[8:12] == b"WAVE"
        )
    elif extension == ".ogg":
        valid = header.startswith(b"OggS")

    if not valid:
        raise ValueError(
            f"محتوای فایل با فرمت صوتی آن مطابقت ندارد: {path.name}"
        )


# ==========================================================
# اعتبارسنجی تصویر جلد
# ==========================================================

def validate_cover_file(path: Path) -> None:
    if path.suffix.lower() not in ALLOWED_COVER_EXTENSIONS:
        raise ValueError(f"فرمت تصویر جلد پشتیبانی نمی‌شود: {path.name}")

    if path.stat().st_size <= 0:
        raise ValueError(f"فایل تصویر جلد خالی است: {path.name}")

    with path.open("rb") as file_obj:
        header = file_obj.read(16)

    is_jpeg = header.startswith(b"\xff\xd8\xff")
    is_png = header.startswith(b"\x89PNG\r\n\x1a\n")
    is_webp = (
        len(header) >= 12
        and header[:4] == b"RIFF"
        and header[8:12] == b"WEBP"
    )

    if not (is_jpeg or is_png or is_webp):
        raise ValueError(
            f"محتوای فایل با فرمت تصویر جلد مطابقت ندارد: {path.name}"
        )


# ==========================================================
# کپی فایل با نام یکتا
# ==========================================================

def safe_copy(source: Path, destination_dir: Path) -> tuple[Path, int]:
    if not source.is_file():
        raise FileNotFoundError(f"فایل منبع پیدا نشد: {source}")

    destination_dir.mkdir(parents=True, exist_ok=True)

    unique_name = f"{uuid.uuid4().hex}{source.suffix.lower()}"
    destination = destination_dir / unique_name

    shutil.copy2(source, destination)

    return destination, destination.stat().st_size


# ==========================================================
# اعتبارسنجی اطلاعات کتاب
# ==========================================================

def validate_book_item(item: Any, index: int) -> dict[str, Any]:
    if not isinstance(item, dict):
        raise ValueError(f"آیتم شماره {index} باید یک دیکشنری باشد.")

    title = as_text(item.get("title"))
    if not title:
        raise ValueError("عنوان کتاب الزامی است.")
    if len(title) > 200:
        raise ValueError("عنوان کتاب نباید بیشتر از ۲۰۰ نویسه باشد.")

    author = as_text(item.get("author"))
    if len(author) > 200:
        raise ValueError("نام نویسنده نباید بیشتر از ۲۰۰ نویسه باشد.")

    media_type = as_text(item.get("type", "pdf")).lower()
    if media_type not in {"pdf", "audio"}:
        raise ValueError("نوع محتوا فقط می‌تواند pdf یا audio باشد.")

    language = as_text(item.get("language", "fa")).lower()

    if media_type == "pdf" and language not in ALLOWED_PDF_LANGUAGES:
        raise ValueError("زبان کتاب PDF فقط می‌تواند fa یا en باشد.")

    if media_type == "audio" and language != "fa":
        raise ValueError(
            "در این کتابخانه فقط کتاب صوتی فارسی مجاز است؛ "
            "language باید fa باشد."
        )

    description = as_text(item.get("description"))
    category = as_text(item.get("category"))
    if not category:
        category = "کتاب صوتی" if media_type == "audio" else "کتاب"
    if len(category) > 100:
        raise ValueError("دسته‌بندی نباید بیشتر از ۱۰۰ نویسه باشد.")

    level = as_text(item.get("level")) or None
    if level and len(level) > 20:
        raise ValueError("سطح کتاب نباید بیشتر از ۲۰ نویسه باشد.")

    normalized: dict[str, Any] = {
        "title": title,
        "author": author,
        "description": description,
        "type": media_type,
        "language": language,
        "category": category,
        "level": level,
        "cover": as_text(item.get("cover")),
    }

    # ---------------- PDF ----------------
    if media_type == "pdf":
        normalized["file"] = validate_media_path(item.get("file", ""))

    # ---------------- کتاب صوتی ----------------
    else:
        episodes = item.get("episodes")
        if not isinstance(episodes, list) or not episodes:
            raise ValueError(
                "برای کتاب صوتی باید حداقل یک قسمت در آرایه episodes تعریف شود."
            )

        prepared_episodes = []
        used_numbers = set()

        for episode_index, episode in enumerate(episodes, start=1):
            if not isinstance(episode, dict):
                raise ValueError(
                    f"اطلاعات قسمت شماره {episode_index} معتبر نیست."
                )

            episode_file = validate_media_path(episode.get("file", ""))

            try:
                episode_number = int(
                    episode.get("episode_number", episode_index)
                )
                duration_seconds = int(
                    episode.get("duration_seconds", 0) or 0
                )
            except (TypeError, ValueError):
                raise ValueError(
                    f"شماره یا مدت‌زمان قسمت {episode_index} "
                    "باید عدد صحیح باشد."
                )

            if episode_number < 1:
                raise ValueError("شماره قسمت باید بزرگ‌تر از صفر باشد.")
            if episode_number in used_numbers:
                raise ValueError(
                    f"شماره قسمت {episode_number} تکراری است."
                )
            if duration_seconds < 0:
                raise ValueError("مدت‌زمان قسمت نمی‌تواند منفی باشد.")

            episode_title = as_text(
                episode.get("title"), f"قسمت {episode_number}"
            )
            if not episode_title:
                episode_title = f"قسمت {episode_number}"
            if len(episode_title) > 200:
                raise ValueError(
                    f"عنوان قسمت {episode_number} بیشتر از ۲۰۰ نویسه است."
                )

            used_numbers.add(episode_number)

            prepared_episodes.append({
                "file": episode_file,
                "title": episode_title,
                "episode_number": episode_number,
                "description": as_text(episode.get("description")),
                "duration_seconds": duration_seconds,
            })

        normalized["episodes"] = sorted(
            prepared_episodes,
            key=lambda episode: episode["episode_number"],
        )

    return normalized


# ==========================================================
# بررسی کتاب تکراری
# ==========================================================

def find_existing_book(Book: Any, title: str, media_type: str, language: str):
    candidates = Book.query.filter_by(
        type=media_type,
        language=language,
    ).all()

    wanted = title.casefold()

    return next(
        (
            book
            for book in candidates
            if as_text(book.title).casefold() == wanted
        ),
        None,
    )


# ==========================================================
# ورود گروهی به دیتابیس Flask
# ==========================================================

def import_to_database(items: list[dict[str, Any]]) -> tuple[int, int, list[str]]:
    from app import app
    from config import UPLOAD_FOLDER
    from models import db, Book, AudioEpisode

    upload_root = Path(UPLOAD_FOLDER).resolve()

    destination_books = upload_root / "books"
    destination_audio = upload_root / "audio"
    destination_covers = upload_root / "covers"

    for folder in (
        ASSET_BOOKS_DIR,
        ASSET_AUDIO_DIR,
        ASSET_COVERS_DIR,
        destination_books,
        destination_audio,
        destination_covers,
    ):
        folder.mkdir(parents=True, exist_ok=True)

    added = 0
    skipped = 0
    errors: list[str] = []

    with app.app_context():
        db.create_all()

        database_path = db.engine.url.database

        print("\nمسیر دیتابیس متصل به Flask:")
        print(database_path or db.engine.url.drivername)

        print("\nمسیر پوشه آپلود واقعی Flask:")
        print(upload_root)

        initial_count = Book.query.count()
        print(f"\nتعداد کتاب‌های موجود قبل از ورود: {initial_count}")

        for index, raw_item in enumerate(items, start=1):
            title = (
                as_text(raw_item.get("title"))
                if isinstance(raw_item, dict)
                else f"آیتم {index}"
            )

            copied_files: list[Path] = []
            committed = False

            print("\n" + "-" * 65)
            print(f"[{index}/{len(items)}] {title}")

            try:
                item = validate_book_item(raw_item, index)

                duplicate = find_existing_book(
                    Book,
                    item["title"],
                    item["type"],
                    item["language"],
                )

                if duplicate:
                    skipped += 1
                    print(
                        "رد شد: کتابی با همین عنوان، نوع و زبان "
                        f"از قبل وجود دارد (شناسه {duplicate.id})."
                    )
                    continue

                # ---------------- کاور ----------------
                source_cover = None
                if item["cover"]:
                    source_cover = find_file(ASSET_COVERS_DIR, item["cover"])
                    if source_cover is None:
                        print(
                            "هشدار: تصویر جلد پیدا نشد و بدون کاور ثبت می‌شود: "
                            f"{item['cover']}"
                        )
                    else:
                        validate_cover_file(source_cover)

                source_pdf = None
                source_episodes: list[tuple[dict[str, Any], Path]] = []

                # ---------------- فایل‌های منبع ----------------
                if item["type"] == "pdf":
                    source_pdf = find_file(ASSET_BOOKS_DIR, item["file"])
                    if source_pdf is None:
                        raise FileNotFoundError(
                            f"فایل PDF پیدا نشد: {item['file']}"
                        )
                    validate_pdf_file(source_pdf)
                else:
                    for episode in item["episodes"]:
                        source_episode = find_file(
                            ASSET_AUDIO_DIR, episode["file"]
                        )
                        if source_episode is None:
                            raise FileNotFoundError(
                                f"فایل قسمت {episode['episode_number']} "
                                f"پیدا نشد: {episode['file']}"
                            )
                        validate_audio_file(source_episode)
                        source_episodes.append((episode, source_episode))

                # ---------------- انتقال کاور ----------------
                cover_url = None
                cover_path = None

                if source_cover is not None:
                    saved_cover, _ = safe_copy(source_cover, destination_covers)
                    copied_files.append(saved_cover)
                    cover_url = f"/api/covers/{saved_cover.name}"
                    cover_path = str(saved_cover.resolve())

                # ---------------- ثبت PDF ----------------
                if item["type"] == "pdf":
                    assert source_pdf is not None

                    saved_pdf, file_size = safe_copy(
                        source_pdf, destination_books
                    )
                    copied_files.append(saved_pdf)

                    book = Book(
                        title=item["title"],
                        author=item["author"],
                        description=item["description"],
                        cover_url=cover_url,
                        cover_path=cover_path,
                        file_url=f"/api/download/books/{saved_pdf.name}",
                        file_path=str(saved_pdf.resolve()),
                        file_size=file_size,
                        type="pdf",
                        category=item["category"],
                        language=item["language"],
                        level=item["level"],
                    )

                    db.session.add(book)
                    db.session.commit()
                    committed = True

                    print(
                        f"ثبت PDF موفق بود | شناسه: {book.id} | "
                        f"زبان: {item['language']} | "
                        f"حجم: {file_size / (1024 * 1024):.2f} MB"
                    )

                # ---------------- ثبت کتاب صوتی ----------------
                else:
                    book = Book(
                        title=item["title"],
                        author=item["author"],
                        description=item["description"],
                        cover_url=cover_url,
                        cover_path=cover_path,
                        file_url="",
                        file_path="",
                        file_size=0,
                        type="audio",
                        category=item["category"],
                        language="fa",
                        level=item["level"],
                    )

                    db.session.add(book)
                    db.session.flush()

                    total_size = 0

                    for episode, source_episode in source_episodes:
                        saved_episode, episode_size = safe_copy(
                            source_episode, destination_audio
                        )
                        copied_files.append(saved_episode)
                        total_size += episode_size

                        db_episode = AudioEpisode(
                            book_id=book.id,
                            episode_number=episode["episode_number"],
                            title=episode["title"],
                            description=episode["description"],
                            file_url="pending",
                            file_path=str(saved_episode.resolve()),
                            file_size=episode_size,
                            duration_seconds=episode["duration_seconds"],
                        )

                        db.session.add(db_episode)
                        db.session.flush()

                        db_episode.file_url = (
                            f"/api/audio-episodes/{db_episode.id}/file"
                        )

                    book.file_size = total_size
                    db.session.commit()
                    committed = True

                    print(
                        f"ثبت کتاب صوتی فارسی موفق بود | شناسه: {book.id} | "
                        f"تعداد قسمت‌ها: {len(source_episodes)} | "
                        f"حجم کل: {total_size / (1024 * 1024):.2f} MB"
                    )

                added += 1

            except Exception as exc:
                db.session.rollback()

                if not committed:
                    for copied_file in copied_files:
                        try:
                            if copied_file.is_file():
                                copied_file.unlink()
                        except OSError:
                            print(
                                "هشدار: پاک‌سازی فایل ناموفق بود: "
                                f"{copied_file}"
                            )
                            traceback.print_exc()

                message = f"ثبت «{title}» ناموفق بود: {exc}"
                errors.append(message)
                print(message)
                traceback.print_exc()

        final_count = Book.query.count()
        db.session.remove()

    # ---------------- گزارش نهایی ----------------
    print("\n" + "=" * 65)
    print("گزارش نهایی ورود گروهی")
    print("=" * 65)

    print(f"تعداد اولیه کتاب‌ها: {initial_count}")
    print(f"تعداد اضافه‌شده: {added}")
    print(f"تعداد تکراری/ردشده: {skipped}")
    print(f"تعداد ناموفق: {len(errors)}")
    print(f"تعداد نهایی کتاب‌ها: {final_count}")

    if final_count != initial_count + added:
        print(
            "هشدار: تعداد نهایی با مجموع مورد انتظار برابر نیست؛ "
            "دیتابیس را بررسی کن."
        )

    if errors:
        print("\nجزئیات خطاها:")
        for error in errors:
            print(f"- {error}")

    return added, skipped, errors


# ==========================================================
# اجرای اصلی
# ==========================================================

def main() -> None:
    print("=" * 65)
    print("کتابخانه شهید بهشتی | ورود گروهی کتاب و رسانه")
    print("PDF فارسی و انگلیسی | کتاب صوتی چندقسمتی فارسی")
    print("=" * 65)

    print(f"مسیر پروژه: {BASE_DIR}")
    print(f"تعداد آیتم‌های تعریف‌شده: {len(MEDIA_LIST)}")

    if not MEDIA_LIST:
        print(
            "\nفهرست MEDIA_LIST خالی است؛ "
            "کتاب‌های قبلی از کد حذف شده‌اند."
        )
        print(
            "نمونه ساختارها را در ابتدای فایل ببین "
            "و کتاب‌های جدید را اضافه کن."
        )
        return

    try:
        added, skipped, errors = import_to_database(MEDIA_LIST)
    except Exception as exc:
        print("\nخطای اصلی اجرای برنامه:")
        print(str(exc))
        traceback.print_exc()
        return

    print("\nعملیات ورود گروهی پایان یافت.")

    if errors:
        print("برای جزئیات، پیام‌های خطای بالا را بررسی کن.")


if __name__ == "__main__":
    main()