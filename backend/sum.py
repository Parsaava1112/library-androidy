
# -*- coding: utf-8 -*-
"""
وارد کردن گروهی PDF خلاصه‌های رسمی کتابخانه شهید بهشتی

ساختار پیشنهادی:
    backend/
      app.py
      models.py
      bulk_import.py
      bulk_import_summaries.py
      assets/
        summaries/
          قلعه حیوانات.pdf
          خلاصه-پیرمرد-و-دریا.pdf

اجرای آزمایشی:
    python bulk_import_summaries.py --dry-run

اجرای واقعی:
    python bulk_import_summaries.py

رد کردن کتاب‌هایی که PDF خلاصه دارند:
    python bulk_import_summaries.py --skip-existing

در صورت نام‌گذاری متفاوت، فایل زیر را بسازید:
    assets/summaries/summary_manifest.csv

نمونه CSV:
    filename,book_id
    خلاصه-قلعه.pdf,12
    notes/my-summary.pdf,15

این اسکریپت از همان دیتابیس bulk_import.py استفاده می‌کند.
"""

from __future__ import annotations

import argparse
import csv
import difflib
import hashlib
import os
import re
import shutil
import sys
import traceback
import unicodedata
import uuid

from collections import defaultdict
from pathlib import Path
from typing import Optional


# ==========================================================
# مسیرها و دیتابیس
# ==========================================================

BASE_DIR = Path(__file__).resolve().parent

ASSETS_DIR = BASE_DIR / "assets"
SUMMARY_ASSETS_DIR = ASSETS_DIR / "summaries"

DB_DIR = BASE_DIR / "db"
DB_PATH = DB_DIR / "library.db"

DB_DIR.mkdir(parents=True, exist_ok=True)

# دقیقاً مانند bulk_import.py
os.environ["DATABASE_URI"] = (
    f"sqlite:///{DB_PATH.as_posix()}"
)


# ==========================================================
# نرمال‌سازی نام‌های فارسی و انگلیسی
# ==========================================================

_DIGIT_TRANSLATION = str.maketrans(
    "۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩",
    "01234567890123456789",
)


def normalize_text(value):

    text = unicodedata.normalize(
        "NFKC",
        str(value or "")
    )

    text = text.translate(_DIGIT_TRANSLATION)

    text = (
        text
        .replace("ك", "ک")
        .replace("ي", "ی")
        .replace("ى", "ی")
        .replace("ـ", "")
    )

    # حذف اعراب و کاراکترهای نامرئی
    text = re.sub(
        r"[\u064B-\u065F\u0670\u200B\u200C\u200D\uFEFF]",
        " ",
        text
    )

    text = text.casefold()

    # یکسان‌سازی خط تیره و فاصله
    text = re.sub(r"[_\-–—]+", " ", text)

    # حذف نشانه‌های نگارشی
    text = re.sub(
        r"[^\w\s]",
        " ",
        text,
        flags=re.UNICODE
    )

    text = re.sub(r"\s+", " ", text).strip()

    return text


def filename_title_variants(pdf_path):

    stem = normalize_text(pdf_path.stem)

    variants = []

    if stem:
        variants.append(stem)

    prefix_patterns = (
        r"^(?:خلاصه(?: کتاب)?|summary(?: of)?|book summary)\s+",
        r"^(?:کتاب)\s+خلاصه\s+",
    )

    suffix_patterns = (
        r"\s+(?:خلاصه(?: کتاب)?|summary|book summary)$",
    )

    changed = True
    current = stem

    while current and changed:

        changed = False

        for pattern in prefix_patterns:

            updated = re.sub(
                pattern,
                "",
                current,
                flags=re.IGNORECASE
            ).strip()

            if updated != current and updated:
                current = updated
                variants.append(current)
                changed = True

        for pattern in suffix_patterns:

            updated = re.sub(
                pattern,
                "",
                current,
                flags=re.IGNORECASE
            ).strip()

            if updated != current and updated:
                current = updated
                variants.append(current)
                changed = True

    # پشتیبانی از نام‌هایی مثل:
    # 15 - قلعه حیوانات.pdf

    numeric_prefix = re.match(
        r"^\d+\s+(.+)$",
        stem
    )

    if numeric_prefix:
        variants.append(
            numeric_prefix.group(1).strip()
        )

    return list(dict.fromkeys(
        value for value in variants if value
    ))


def book_id_from_filename(pdf_path):

    stem = normalize_text(pdf_path.stem)

    patterns = (
        r"^(?:book|summary|خلاصه(?: کتاب)?)\s+(\d+)(?:\s+(?:summary|خلاصه))?$",
        r"^(\d+)\s+(?:summary|خلاصه)$",
    )

    for pattern in patterns:

        match = re.fullmatch(
            pattern,
            stem,
            flags=re.IGNORECASE
        )

        if match:
            try:
                return int(match.group(1))
            except ValueError:
                return None

    return None


# ==========================================================
# کشف PDFها
# ==========================================================

def discover_summary_pdfs():

    found = {}

    # پوشه اختصاصی خلاصه‌ها
    if SUMMARY_ASSETS_DIR.is_dir():

        for path in SUMMARY_ASSETS_DIR.rglob("*"):

            if (
                path.is_file()
                and path.suffix.lower() == ".pdf"
            ):

                found[str(path.resolve()).casefold()] = path

    # سازگاری با PDFهای مستقیم داخل assets
    if ASSETS_DIR.is_dir():

        for path in ASSETS_DIR.glob("*.pdf"):

            if path.is_file():

                found[str(path.resolve()).casefold()] = path

    return sorted(
        found.values(),
        key=lambda item: item.name.casefold()
    )


def normalized_relative_path(path):

    try:
        relative = path.resolve().relative_to(
            ASSETS_DIR.resolve()
        )
    except ValueError:
        relative = path

    return (
        str(relative)
        .replace("\\", "/")
        .casefold()
        .strip("/")
    )


# ==========================================================
# فایل راهنمای تطبیق اختیاری
# ==========================================================

def load_manifest(
    manifest_path,
    books_by_id,
    books_by_title
):

    if not manifest_path.exists():
        return {}

    mapping = {}

    with manifest_path.open(
        "r",
        encoding="utf-8-sig",
        newline=""
    ) as handle:

        reader = csv.DictReader(handle)

        if (
            not reader.fieldnames
            or "filename" not in reader.fieldnames
        ):
            raise ValueError(
                "ستون filename در manifest وجود ندارد."
            )

        for line_number, row in enumerate(reader, start=2):

            filename = (
                row.get("filename") or ""
            ).strip()

            if not filename:
                continue

            book = None

            raw_id = (
                row.get("book_id") or ""
            ).strip()

            raw_title = (
                row.get("book_title") or ""
            ).strip()

            if raw_id:

                try:
                    book = books_by_id.get(
                        int(raw_id)
                    )
                except ValueError:

                    raise ValueError(
                        f"خط {line_number}: "
                        f"شناسه کتاب نامعتبر است: {raw_id}"
                    )

            elif raw_title:

                title_key = normalize_text(raw_title)

                matches = books_by_title.get(
                    title_key,
                    []
                )

                if len(matches) == 1:
                    book = matches[0]

                elif len(matches) > 1:
                    raise ValueError(
                        f"عنوان کتاب در دیتابیس تکراری است: "
                        f"{raw_title}"
                    )

            if book is None:
                raise ValueError(
                    f"کتاب معتبر برای فایل {filename} پیدا نشد."
                )

            key = (
                filename
                .replace("\\", "/")
                .casefold()
                .strip("/")
            )

            if (
                key in mapping
                and mapping[key].id != book.id
            ):
                raise ValueError(
                    f"برای {filename} دو کتاب متفاوت ثبت شده است."
                )

            mapping[key] = book

    return mapping


def find_manifest_book(pdf_path, manifest):

    relative_key = normalized_relative_path(
        pdf_path
    )

    base_key = pdf_path.name.casefold()

    relative_match = manifest.get(relative_key)
    base_match = manifest.get(base_key)

    if (
        relative_match
        and base_match
        and relative_match.id != base_match.id
    ):
        raise ValueError(
            f"فایل {pdf_path.name} در manifest "
            "دو مقصد متفاوت دارد."
        )

    return relative_match or base_match


# ==========================================================
# تطبیق PDF با کتاب
# ==========================================================

def match_pdf_to_book(
    pdf_path,
    books_by_id,
    books_by_title,
    manifest
):

    # اولویت اول: فایل manifest
    manifest_book = find_manifest_book(
        pdf_path,
        manifest
    )

    if manifest_book:
        return manifest_book, "manifest", []

    # اولویت دوم: شناسه داخل نام فایل
    explicit_id = book_id_from_filename(
        pdf_path
    )

    if explicit_id is not None:

        book = books_by_id.get(explicit_id)

        if book:
            return book, "شناسه داخل نام فایل", []

        return None, "شناسه کتاب پیدا نشد", []

    # اولویت سوم: تطبیق دقیق عنوان
    for variant in filename_title_variants(pdf_path):

        matches = books_by_title.get(
            variant,
            []
        )

        if len(matches) == 1:
            return matches[0], "تطبیق عنوان", []

        if len(matches) > 1:

            names = [
                f"{book.title} (ID={book.id})"
                for book in matches
            ]

            return (
                None,
                "عنوان تکراری در دیتابیس",
                names
            )

    # تطبیق تقریبی فقط برای پیشنهاد است.
    # هیچ تطبیق حدسی به‌صورت خودکار وارد نمی‌شود.

    candidate = (
        filename_title_variants(pdf_path)[-1:]
        or [normalize_text(pdf_path.stem)]
    )

    suggestions = []

    if candidate and books_by_title:

        close = difflib.get_close_matches(
            candidate[0],
            list(books_by_title.keys()),
            n=3,
            cutoff=0.55,
        )

        for key in close:

            for book in books_by_title[key][:2]:

                suggestions.append(
                    f"{book.title} (ID={book.id})"
                )

    return None, "عنوان دقیق پیدا نشد", suggestions


# ==========================================================
# بررسی PDF و استخراج متن خلاصه
# ==========================================================

def is_valid_pdf(path):

    try:

        with path.open("rb") as handle:
            return handle.read(5) == b"%PDF-"

    except OSError:
        return False


def extract_summary_text(
    pdf_path,
    max_pages=120,
    max_chars=100000
):

    from pypdf import PdfReader

    reader = PdfReader(
        str(pdf_path),
        strict=False
    )

    if reader.is_encrypted:

        try:
            reader.decrypt("")
        except Exception:
            return ""

    parts = []
    total_chars = 0

    for page in reader.pages[:max_pages]:

        page_text = (
            page.extract_text() or ""
        ).strip()

        if page_text:

            remaining = max_chars - total_chars

            if remaining <= 0:
                break

            parts.append(
                page_text[:remaining]
            )

            total_chars += min(
                len(page_text),
                remaining
            )

        if total_chars >= max_chars:
            break

    return "\n\n".join(parts)[:max_chars]


def sha256_file(path):

    digest = hashlib.sha256()

    with path.open("rb") as handle:

        for chunk in iter(
            lambda: handle.read(1024 * 1024),
            b""
        ):
            digest.update(chunk)

    return digest.hexdigest()


def is_inside_directory(path, parent):

    try:

        path.resolve().relative_to(
            parent.resolve()
        )

        return True

    except (ValueError, OSError):
        return False


# ==========================================================
# عملیات اصلی ورود گروهی
# ==========================================================

def run_import(
    dry_run=False,
    skip_existing=False
):

    if not ASSETS_DIR.is_dir():

        print(
            f"خطا: پوشه assets پیدا نشد: {ASSETS_DIR}"
        )

        return 2

    pdf_files = discover_summary_pdfs()

    if not pdf_files:

        print("هیچ PDF خلاصه‌ای پیدا نشد.")

        print(
            f"PDFها را در این مسیر قرار بده:\n"
            f"{SUMMARY_ASSETS_DIR}"
        )

        return 1

    # اتصال به برنامه Flask
    sys.path.insert(
        0,
        str(BASE_DIR)
    )

    try:

        from app import app
        from models import db, Book

    except Exception:

        print(
            "وارد کردن app.py یا models.py ناموفق بود."
        )

        traceback.print_exc()

        return 2

    added = 0
    skipped = 0
    failed = 0

    with app.app_context():

        try:

            # ==================================================
            # بررسی اتصال دیتابیس
            # ==================================================

            actual_db = db.engine.url.database

            if not actual_db:

                raise RuntimeError(
                    "مسیر دیتابیس SQLite دریافت نشد."
                )

            actual_db_path = Path(
                actual_db
            ).resolve()

            expected_db_path = DB_PATH.resolve()

            print("\nمسیر دیتابیس مورد انتظار:")
            print(expected_db_path)

            print("مسیر دیتابیس Flask:")
            print(actual_db_path)

            if actual_db_path != expected_db_path:

                raise RuntimeError(
                    "مسیر دیتابیس Flask با مسیر "
                    "bulk_import.py یکسان نیست. "
                    "عملیات برای جلوگیری از ثبت اشتباه متوقف شد."
                )

            db.create_all()

            # ==================================================
            # بررسی پشتیبانی PDF خلاصه
            # ==================================================

            if (
                not hasattr(Book, "summary_pdf_path")
                or not hasattr(Book, "summary_text")
            ):

                raise RuntimeError(
                    "مدل Book فیلدهای summary_pdf_path "
                    "و summary_text را ندارد. "
                    "ابتدا models.py و app.py اصلاح‌شده "
                    "برای PDF خلاصه را نصب کن."
                )

            from sqlalchemy import inspect

            columns = {
                column["name"]
                for column in inspect(db.engine).get_columns(
                    "books"
                )
            }

            required_columns = {
                "summary_pdf_path",
                "summary_text"
            }

            missing_columns = required_columns - columns

            if missing_columns:

                raise RuntimeError(
                    "ستون‌های دیتابیس وجود ندارند: "
                    + ", ".join(sorted(missing_columns))
                )

            # ==================================================
            # خواندن کتاب‌ها
            # ==================================================

            books = (
                Book.query
                .order_by(Book.id.asc())
                .all()
            )

            books_by_id = {
                book.id: book
                for book in books
            }

            books_by_title = defaultdict(list)

            for book in books:

                key = normalize_text(
                    book.title
                )

                if key:
                    books_by_title[key].append(book)

            # ==================================================
            # بارگذاری manifest
            # ==================================================

            manifest_path = (
                SUMMARY_ASSETS_DIR
                / "summary_manifest.csv"
            )

            manifest = load_manifest(
                manifest_path,
                books_by_id,
                books_by_title
            )

            print("\n" + "=" * 68)
            print("کتابخانه شهید بهشتی")
            print("ورود گروهی PDF خلاصه کتاب‌ها")
            print("=" * 68)

            print(
                f"PDFهای پیدا‌شده: {len(pdf_files)}"
            )

            print(
                f"کتاب‌های دیتابیس: {len(books)}"
            )

            print(
                f"مسیر خلاصه‌ها: {SUMMARY_ASSETS_DIR}"
            )

            # ==================================================
            # تطبیق تمام فایل‌ها قبل از ثبت
            # ==================================================

            plans = []
            unmatched = []

            matched_by_book = defaultdict(list)

            for pdf in pdf_files:

                if not is_valid_pdf(pdf):

                    unmatched.append(
                        (
                            pdf,
                            "فایل PDF معتبر نیست",
                            []
                        )
                    )

                    continue

                try:

                    book, method, suggestions = (
                        match_pdf_to_book(
                            pdf,
                            books_by_id,
                            books_by_title,
                            manifest
                        )
                    )

                except Exception as exc:

                    unmatched.append(
                        (
                            pdf,
                            f"خطا در manifest: {exc}",
                            []
                        )
                    )

                    continue

                if book is None:

                    unmatched.append(
                        (
                            pdf,
                            method,
                            suggestions
                        )
                    )

                    continue

                plans.append(
                    (pdf, book, method)
                )

                matched_by_book[book.id].append(
                    pdf
                )

            # ==================================================
            # جلوگیری از انتخاب تصادفی بین چند خلاصه یک کتاب
            # ==================================================

            duplicate_book_ids = {
                book_id
                for book_id, files in matched_by_book.items()
                if len(files) > 1
            }

            for book_id in sorted(duplicate_book_ids):

                files = matched_by_book[book_id]
                book = books_by_id[book_id]

                print(
                    f"\nتطبیق مبهم برای کتاب "
                    f"{book.title} (ID={book.id}):"
                )

                for path in files:
                    print(f"  - {path}")

                print(
                    "هیچ‌کدام خودکار وارد نمی‌شوند."
                )

            safe_plans = [
                item
                for item in plans
                if item[1].id not in duplicate_book_ids
            ]

            # ==================================================
            # نمایش نتیجه تطبیق
            # ==================================================

            print("\nنتیجه تطبیق:")

            for pdf, book, method in safe_plans:

                print(
                    f"✓ {pdf.name} --> "
                    f"{book.title} "
                    f"(ID={book.id}) "
                    f"[{method}]"
                )

            for pdf, reason, suggestions in unmatched:

                print(
                    f"? {pdf.name} --> "
                    f"تطبیق نشد: {reason}"
                )

                for suggestion in suggestions:

                    print(
                        f"    پیشنهاد: {suggestion}"
                    )

            # ==================================================
            # حالت آزمایشی
            # ==================================================

            if dry_run:

                print(
                    "\nحالت dry-run فعال است؛ "
                    "هیچ PDF خلاصه‌ای ذخیره نشد."
                )

                print(
                    f"تطبیق قطعی: {len(safe_plans)}"
                )

                print(
                    f"تطبیق نامشخص یا نامعتبر: "
                    f"{len(unmatched) + sum(len(matched_by_book[i]) for i in duplicate_book_ids)}"
                )

                return 0

            # ==================================================
            # پوشه مقصد
            # ==================================================

            upload_folder = Path(
                app.config.get("UPLOAD_FOLDER")
                or (BASE_DIR / "uploads")
            )

            destination_dir = (
                upload_folder / "summaries"
            ).resolve()

            destination_dir.mkdir(
                parents=True,
                exist_ok=True
            )

            # ==================================================
            # ثبت PDFها
            # ==================================================

            for index, (source_pdf, book, method) in enumerate(
                safe_plans,
                start=1
            ):

                print("\n" + "-" * 60)

                print(
                    f"[{index}/{len(safe_plans)}] "
                    f"{book.title} (ID={book.id})"
                )

                copied_path = None

                try:

                    # رد کردن خلاصه‌های موجود
                    if skip_existing and book.summary_pdf_path:

                        existing_path = Path(
                            book.summary_pdf_path
                        )

                        if existing_path.is_file():

                            print(
                                "رد شد: PDF خلاصه قبلاً ثبت شده است."
                            )

                            skipped += 1
                            continue

                    # جلوگیری از ثبت دوباره همان PDF
                    if book.summary_pdf_path:

                        existing_path = Path(
                            book.summary_pdf_path
                        )

                        if (
                            existing_path.is_file()
                            and sha256_file(existing_path)
                            == sha256_file(source_pdf)
                        ):

                            print(
                                "رد شد: همین PDF قبلاً ثبت شده است."
                            )

                            skipped += 1
                            continue

                    # استخراج متن PDF
                    extracted_text = extract_summary_text(
                        source_pdf
                    )

                    # ساخت نام یکتا
                    safe_filename = (
                        f"book_{book.id}_"
                        f"{uuid.uuid4().hex}.pdf"
                    )

                    copied_path = (
                        destination_dir / safe_filename
                    )

                    # کپی فایل
                    shutil.copy2(
                        source_pdf,
                        copied_path
                    )

                    old_path_value = (
                        book.summary_pdf_path
                    )

                    # ثبت در دیتابیس
                    book.summary_pdf_path = str(
                        copied_path.resolve()
                    )

                    book.summary_text = extracted_text

                    db.session.commit()

                    # حذف خلاصه قبلی فقط پس از commit موفق
                    if old_path_value:

                        old_path = Path(
                            old_path_value
                        )

                        if (
                            old_path.is_file()
                            and old_path.resolve()
                            != copied_path.resolve()
                            and is_inside_directory(
                                old_path,
                                destination_dir
                            )
                        ):

                            try:
                                old_path.unlink()

                            except OSError as cleanup_error:

                                print(
                                    "هشدار حذف فایل قبلی: "
                                    f"{cleanup_error}"
                                )

                    size_mb = (
                        copied_path.stat().st_size
                        / (1024 * 1024)
                    )

                    print("ثبت موفق")

                    print(
                        f"عنوان: {book.title}"
                    )

                    print(
                        f"شناسه: {book.id}"
                    )

                    print(
                        f"نام PDF: {source_pdf.name}"
                    )

                    print(
                        f"حجم: {size_mb:.2f} MB"
                    )

                    print(
                        f"متن استخراج‌شده: "
                        f"{len(extracted_text):,} نویسه"
                    )

                    print(
                        f"مسیر ذخیره: {copied_path}"
                    )

                    print(
                        f"API: /api/books/{book.id}/summary-pdf"
                    )

                    if not extracted_text:

                        print(
                            "هشدار: متن از PDF استخراج نشد. "
                            "اگر فایل اسکن‌شده است باید OCR شود."
                        )

                    added += 1

                except Exception as exc:

                    db.session.rollback()

                    if (
                        copied_path
                        and copied_path.exists()
                    ):

                        try:
                            copied_path.unlink()
                        except OSError:
                            pass

                    failed += 1

                    print(
                        f"خطا در ثبت {source_pdf.name}: {exc}"
                    )

                    traceback.print_exc()

            db.session.remove()

            # ==================================================
            # گزارش نهایی
            # ==================================================

            ambiguous_count = sum(
                len(matched_by_book[i])
                for i in duplicate_book_ids
            )

            print("\n" + "=" * 68)
            print("گزارش نهایی")
            print("=" * 68)

            print(
                f"PDFهای پیدا‌شده: {len(pdf_files)}"
            )

            print(
                f"ثبت یا به‌روزرسانی‌شده: {added}"
            )

            print(
                f"قبلاً ثبت‌شده یا ردشده: {skipped}"
            )

            print(
                f"نامشخص یا مبهم: "
                f"{len(unmatched) + ambiguous_count}"
            )

            print(
                f"خطا هنگام ذخیره: {failed}"
            )

            print(
                "\nپس از تازه‌سازی فهرست کتاب‌ها، "
                "دکمه «خلاصه کتاب» فایل جدید را باز می‌کند."
            )

            return (
                1
                if failed or unmatched or duplicate_book_ids
                else 0
            )

        except Exception as exc:

            db.session.rollback()

            print("\nخطای اصلی عملیات:")
            print(str(exc))

            traceback.print_exc()

            return 2


# ==========================================================
# آرگومان‌های اجرا
# ==========================================================

def parse_args():

    parser = argparse.ArgumentParser(
        description=(
            "ورود گروهی PDF خلاصه کتاب‌های "
            "کتابخانه شهید بهشتی"
        )
    )

    parser.add_argument(
        "--dry-run",
        action="store_true",
        help=(
            "فقط تطبیق نام فایل‌ها را نمایش بده "
            "و PDFها را وارد نکن"
        ),
    )

    parser.add_argument(
        "--skip-existing",
        action="store_true",
        help=(
            "اگر کتاب PDF خلاصه دارد، "
            "آن را جایگزین نکن"
        ),
    )

    return parser.parse_args()


def main():

    args = parse_args()

    exit_code = run_import(
        dry_run=args.dry_run,
        skip_existing=args.skip_existing,
    )

    raise SystemExit(exit_code)


if __name__ == "__main__":
    main()
