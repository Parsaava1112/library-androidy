
# -*- coding: utf-8 -*-
"""
وارد کردن گروهی کتاب‌های PDF و کتاب‌های صوتی چندقسمتی
به دیتابیس کتابخانه شهید بهشتی

نکته:
این اسکریپت باید در محیط اجرای Flask اجرا شود تا دقیقاً
از همان دیتابیس برنامه استفاده کند.
"""

import os
import sys
import uuid
import shutil
import traceback
from pathlib import Path

# ==========================================================
# تنظیم مسیرهای اصلی
# ==========================================================

BASE_DIR = Path(__file__).resolve().parent

ASSETS_DIR = BASE_DIR / "assets"
UPLOAD_DIR = BASE_DIR / "uploads"

DB_DIR = BASE_DIR / "db"
DB_DIR.mkdir(parents=True, exist_ok=True)

DB_PATH = DB_DIR / "library.db"

DEST_BOOKS = UPLOAD_DIR / "books"
DEST_AUDIO = UPLOAD_DIR / "audio"
DEST_COVERS = UPLOAD_DIR / "covers"

# ==========================================================
# تنظیم مهم دیتابیس
# ==========================================================

# این مقدار باید قبل از import کردن app تنظیم شود.
# برای مثال در Docker مسیر نهایی می‌شود:
# /app/db/library.db

DATABASE_URI = f"sqlite:///{DB_PATH.as_posix()}"

os.environ["DATABASE_URI"] = DATABASE_URI

# ==========================================================
# لیست کتاب‌ها و رسانه‌ها
# ==========================================================

MEDIA_LIST = [
    {
        "title": "بینوایان جلد دوم",
        "author": "ویکتور هوگو",
        "description": "مجموعه‌ای از داستان دختری در فرانسه.",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "b.pdf",
        "cover": "b.jfif",
    },
    {
        "title": "پیرمرد و دریا",
        "author": "ارنست همینگوی",
        "description": "داستانی از مردی در دریا",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "man.pdf",
        "cover": "man.jfif",
    },
    {
        "title": "دراکولا",
        "author": "برام استوکر",
        "description": "دراکولا",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "dar.pdf",
        "cover": "dar.jfif",
    },
    {
        "title": "دور دنیا در 80 روز",
        "author": "ژول ورن",
        "description": "داستانی زیبا از ژول ورن",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "dor.pdf",
        "cover": "dor.jfif",
    },
    {
        "title": "قلعه حیوانات",
        "author": "جورج اورول",
        "description": "داستانی از حیوانات",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "animal.pdf",
        "cover": "animal.jfif",
    },
    {
        "title": "کتابخانه نیمه شب",
        "author": "مت هیگ",
        "description": "داستانی از کتابخانه",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "lib.pdf",
        "cover": "lib.jfif",
    },
    {
        "title": "هری پاتر و حفره اسرار آمیز",
        "author": "جی.کی.رولینگ",
        "description": "داستانی های هری پاتر",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "har1.pdf",
        "cover": "har1.jfif",
    },
    {
        "title": "هری پاتر و جام آتش 1",
        "author": "جی.کی.رولینگ",
        "description": "داستانی های هری پاتر",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "har2.pdf",
        "cover": "har2.jfif",
    },
    {
        "title": "هری پاتر و جام آتش 2",
        "author": "جی.کی.رولینگ",
        "description": "داستانی های هری پاتر",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "har3.pdf",
        "cover": "har2.jfif",
    },
    {
        "title": "هری پاتر و زندانی آزکابان",
        "author": "جی.کی.رولینگ",
        "description": "داستانی های هری پاتر",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "har4.pdf",
        "cover": "har3.jfif",
    },
    {
        "title": "هری پاتر و سنگ جادو",
        "author": "جی.کی.رولینگ",
        "description": "داستانی های هری پاتر",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "har5.pdf",
        "cover": "har4.jfif",
    },
    {
        "title": "هری پاتر و شاهزاده دورگه",
        "author": "جی.کی.رولینگ",
        "description": "داستانی های هری پاتر",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "har6.pdf",
        "cover": "har5.jfif",
    },
    {
        "title": "هری پاتر و فرزند نفرین شده",
        "author": "جی.کی.رولینگ",
        "description": "داستانی های هری پاتر",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "har7.pdf",
        "cover": "har6.jfif",
    },
    {
        "title": "هری پاتر و محفل ققنوس 1",
        "author": "جی.کی.رولینگ",
        "description": "داستانی های هری پاتر",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "har8.pdf",
        "cover": "har7.jfif",
    },
    {
        "title": "هری پاتر و محفل ققنوس 2",
        "author": "جی.کی.رولینگ",
        "description": "داستانی های هری پاتر",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "har9.pdf",
        "cover": "har7.jfif",
    },
    {
        "title": "هری پاتر و محفل ققنوس 3",
        "author": "جی.کی.رولینگ",
        "description": "داستانی های هری پاتر",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "har10.pdf",
        "cover": "har7.jfif",
    },
    {
        "title": "هری پاتر و یادگاران مرگ 1",
        "author": "جی.کی.رولینگ",
        "description": "داستانی های هری پاتر",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "har11.pdf",
        "cover": "har8.jfif",
    },
    {
        "title": "هری پاتر و یادگاران مرگ 2",
        "author": "جی.کی.رولینگ",
        "description": "داستانی های هری پاتر",
        "type": "pdf",
        "category": "کتاب",
        "language": "fa",
        "file": "har12.pdf",
        "cover": "har8.jfif",
    },
]

# ==========================================================
# ساخت پوشه‌ها
# ==========================================================

def ensure_folders():
    folders = [
        ASSETS_DIR,
        ASSETS_DIR / "books",
        ASSETS_DIR / "audio",
        ASSETS_DIR / "covers",
        DEST_BOOKS,
        DEST_AUDIO,
        DEST_COVERS,
        DB_DIR,
    ]

    for folder in folders:
        folder.mkdir(parents=True, exist_ok=True)


# ==========================================================
# پیدا کردن فایل‌ها
# ==========================================================

def find_file(folder: Path, filename: str):
    if not filename:
        return None

    direct_path = folder / filename

    if direct_path.is_file():
        return direct_path

    if folder.is_dir():
        for item in folder.iterdir():
            if item.is_file() and item.name.lower() == filename.lower():
                return item

    return None


def find_asset_file(filename: str, media_type: str):
    folders = {
        "pdf": ASSETS_DIR / "books",
        "audio": ASSETS_DIR / "audio",
    }

    folder = folders.get(media_type)

    if folder is None:
        raise ValueError(f"نوع رسانه نامعتبر است: {media_type}")

    return find_file(folder, filename)


def find_cover_file(filename: str):
    return find_file(ASSETS_DIR / "covers", filename)


# ==========================================================
# کپی فایل با نام یکتا
# ==========================================================

def safe_copy(src: Path, destination: Path):
    if not src or not src.is_file():
        raise FileNotFoundError(f"فایل پیدا نشد: {src}")

    destination.mkdir(parents=True, exist_ok=True)

    extension = src.suffix.lower()
    unique_name = f"{uuid.uuid4().hex}{extension}"

    dst = destination / unique_name

    shutil.copy2(src, dst)

    return dst, dst.stat().st_size


# ==========================================================
# اتصال و بررسی دیتابیس
# ==========================================================

def import_to_database(items):
    """Import PDF books and episodic audiobooks.

    PDF item example: {"type": "pdf", "file": "book.pdf"}
    Audio item example: {"type": "audio", "episodes": [
        {"file": "part-01.mp3", "title": "قسمت اول", "episode_number": 1}
    ]}
    Audio assets are read from backend/assets/audio.
    """
    sys.path.insert(0, str(BASE_DIR))
    from app import app
    from models import db, Book, AudioEpisode

    added = 0
    skipped = 0
    errors = []

    with app.app_context():
        actual_db_path = db.engine.url.database
        if actual_db_path:
            actual_db_path = str(Path(actual_db_path).resolve())
            expected_db_path = str(DB_PATH.resolve())
            print("\nمسیر دیتابیس مورد انتظار:")
            print(expected_db_path)
            print("مسیر دیتابیس Flask:")
            print(actual_db_path)
            if actual_db_path != expected_db_path:
                raise RuntimeError(
                    "مسیر دیتابیس Flask با مسیر Bulk Import یکسان نیست؛ عملیات متوقف شد."
                )

        db.create_all()
        initial_count = Book.query.count()
        print(f"\nتعداد کتاب‌های موجود قبل از عملیات: {initial_count}")

        for index, item in enumerate(items, start=1):
            title = str(item.get("title", "")).strip()
            if not title:
                errors.append(f"آیتم {index}: عنوان خالی است")
                continue

            media_type = str(item.get("type", "pdf")).strip().lower()
            cover_name = str(item.get("cover", "")).strip()
            copied_files = []

            print("\n" + "-" * 55)
            print(f"[{index}/{len(items)}] {title}")

            try:
                if media_type not in ("pdf", "audio"):
                    raise ValueError(f"نوع رسانه نامعتبر است: {media_type}")

                if Book.query.filter_by(title=title).first():
                    skipped += 1
                    print("رد شد: این عنوان قبلاً ثبت شده است.")
                    continue

                cover_url = None
                cover_path = None
                if cover_name:
                    source_cover = find_cover_file(cover_name)
                    if source_cover is not None:
                        saved_cover, _ = safe_copy(source_cover, DEST_COVERS)
                        copied_files.append(saved_cover)
                        cover_url = f"/api/covers/{saved_cover.name}"
                        cover_path = str(saved_cover.resolve())
                    else:
                        print(f"هشدار: کاور پیدا نشد: {cover_name}")

                if media_type == "pdf":
                    file_name = str(item.get("file", "")).strip()
                    if not file_name:
                        raise ValueError("نام فایل PDF مشخص نشده است.")
                    source_file = find_asset_file(file_name, "pdf")
                    if source_file is None:
                        raise FileNotFoundError(f"فایل PDF پیدا نشد: {file_name}")
                    saved_file, file_size = safe_copy(source_file, DEST_BOOKS)
                    copied_files.append(saved_file)
                    book = Book(
                        title=title,
                        author=item.get("author", ""),
                        description=item.get("description", ""),
                        cover_url=cover_url,
                        cover_path=cover_path,
                        file_url=f"/api/download/books/{saved_file.name}",
                        file_path=str(saved_file.resolve()),
                        file_size=file_size,
                        type="pdf",
                        category=item.get("category", "کتاب"),
                        language=item.get("language", "fa"),
                        level=item.get("level"),
                    )
                    db.session.add(book)
                    db.session.commit()
                    print(f"ثبت PDF با شناسه {book.id}؛ حجم {file_size / (1024 * 1024):.2f} MB")
                else:
                    episodes = item.get("episodes")
                    if not isinstance(episodes, list) or not episodes:
                        raise ValueError("برای کتاب صوتی باید آرایه episodes شامل فایل‌های صوتی باشد.")

                    book = Book(
                        title=title,
                        author=item.get("author", ""),
                        description=item.get("description", ""),
                        cover_url=cover_url,
                        cover_path=cover_path,
                        file_url="",
                        file_path="",
                        file_size=0,
                        type="audio",
                        category=item.get("category", "کتاب صوتی"),
                        language=item.get("language", "fa"),
                        level=item.get("level"),
                    )
                    db.session.add(book)
                    db.session.flush()
                    total_size = 0
                    used_numbers = set()

                    for episode_index, episode_data in enumerate(episodes, start=1):
                        episode_file = str(episode_data.get("file", "")).strip()
                        if not episode_file:
                            raise ValueError(f"نام فایل قسمت {episode_index} مشخص نشده است.")
                        number = int(episode_data.get("episode_number", episode_index))
                        if number < 1 or number in used_numbers:
                            raise ValueError(f"شماره قسمت {number} تکراری یا نامعتبر است.")
                        used_numbers.add(number)
                        source_episode = find_asset_file(episode_file, "audio")
                        if source_episode is None:
                            raise FileNotFoundError(f"فایل صوتی پیدا نشد: {episode_file}")
                        if source_episode.suffix.lower() not in {".mp3", ".wav", ".ogg"}:
                            raise ValueError(f"فرمت فایل صوتی پشتیبانی نمی‌شود: {episode_file}")
                        saved_episode, episode_size = safe_copy(source_episode, DEST_AUDIO)
                        copied_files.append(saved_episode)
                        total_size += episode_size
                        episode = AudioEpisode(
                            book_id=book.id,
                            episode_number=number,
                            title=str(episode_data.get("title", f"قسمت {number}"))[:200],
                            description=str(episode_data.get("description", "")),
                            file_url="pending",
                            file_path=str(saved_episode.resolve()),
                            file_size=episode_size,
                            duration_seconds=max(0, int(episode_data.get("duration_seconds", 0))),
                        )
                        db.session.add(episode)
                        db.session.flush()
                        episode.file_url = f"/api/audio-episodes/{episode.id}/file"

                    book.file_size = total_size
                    db.session.commit()
                    print(f"ثبت کتاب صوتی با شناسه {book.id} و {len(episodes)} قسمت؛ حجم کل {total_size / (1024 * 1024):.2f} MB")

                added += 1

            except Exception as exc:
                db.session.rollback()
                for copied_file in copied_files:
                    try:
                        if copied_file.exists():
                            copied_file.unlink()
                    except OSError:
                        pass
                message = f"آیتم «{title}» ثبت نشد: {exc}"
                errors.append(message)
                print(message)
                traceback.print_exc()

        db.session.remove()
        final_count = Book.query.count()
        print("\n" + "=" * 60)
        print("گزارش عملیات ورود گروهی")
        print("=" * 60)
        print(f"تعداد اولیه: {initial_count}")
        print(f"تعداد اضافه‌شده: {added}")
        print(f"تعداد تکراری: {skipped}")
        print(f"تعداد نهایی: {final_count}")
        if final_count != initial_count + added:
            print("هشدار: تعداد نهایی با تعداد مورد انتظار مطابقت ندارد.")

    return added, skipped, errors


# ==========================================================
# اجرای اصلی
# ==========================================================

def main():

    print("=" * 60)
    print("کتابخانه شهید بهشتی")
    print("مدرسه استعدادهای درخشان شهید بهشتی")
    print("ناحیه ۲ شهرری - متوسطه اول")
    print("سیستم ورود گروهی کتاب و رسانه")
    print("=" * 60)

    print(f"\nمسیر پروژه: {BASE_DIR}")
    print(f"مسیر دیتابیس: {DB_PATH}")

    if not ASSETS_DIR.exists():
        print("\nخطا: پوشه assets پیدا نشد.")
        return

    ensure_folders()

    print(f"\nتعداد آیتم‌ها: {len(MEDIA_LIST)}")

    try:
        added, skipped, errors = import_to_database(MEDIA_LIST)

    except Exception as exc:
        print("\nخطای اصلی اجرای برنامه:")
        print(str(exc))
        traceback.print_exc()
        return

    print("\n" + "=" * 60)
    print("نتیجه نهایی عملیات")
    print("=" * 60)

    print(f"موفق: {added}")
    print(f"تکراری: {skipped}")
    print(f"ناموفق: {len(errors)}")

    if errors:
        print("\nجزئیات خطاها:")

        for error in errors:
            print(f"- {error}")

    print("\nعملیات به پایان رسید.")


if __name__ == "__main__":
    main()
