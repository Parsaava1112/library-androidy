import random
from datetime import datetime, timedelta
from models import db, User, Book, Rating, UserActivity, UserBookProgress

class RuleBasedAIEngine:
    """
    موتور هوش مصنوعی شرطی برای کتابخانه شهید بهشتی
    - توصیه کتاب بر اساس سابقه مطالعه و علاقه‌مندی‌ها
    - تولید پیام‌های انگیزشی بر اساس وضعیت کاربر
    """

    def __init__(self):
        # قوانین انگیزشی
        self.motivational_messages = {
            'welcome_back': [
                "سلام {name} عزیز! خوش آمدی. امروز چه کتابی رو شروع می‌کنی؟",
                "برگشتی! {name} جان، کتابخانه منتظرته. بیا یه کتاب خوب انتخاب کنیم.",
            ],
            'streak_3': [
                "{name} عزیز، ۳ روز متوالی مطالعه! عالیه، همینطور ادامه بده.",
                "آفرین {name} جان! استمرار کلید موفقیتت. ۳ روز پشت سر هم مطالعه کردی.",
            ],
            'streak_7': [
                "یک هفته کامل مطالعه! {name}، تو یه قهرمان واقعی هستی.",
                "{name} عزیز، ۷ روز متوالی! این یعنی تعهد. بهت افتخار می‌کنیم.",
            ],
            'streak_30': [
                "یک ماه کامل! {name}، تو الگوی دیگرانی. کتابخانه شهید بهشتی بهت افتخار می‌کنه.",
                "{name} جان، ۳۰ روز متوالی مطالعه! این یعنی عشق به دانش.",
            ],
            'inactive_3': [
                "{name} عزیز، دلمون برات تنگ شده. یه سر به کتابخانه بزن.",
                "چند روزی نیستی {name} جان. یه کتاب کوتاه شروع کن، دوباره گرم می‌شی.",
            ],
            'completed_book': [
                "تبریک {name}! کتاب «{book_title}» رو تموم کردی. کتاب بعدی چیه؟",
                "آفرین {name} جان! «{book_title}» رو تموم کردی. امتیازت رو ثبت کن.",
            ],
            'new_book': [
                "{name} عزیز، کتاب جدید «{book_title}» اضافه شد. حتماً ببین.",
                "یه کتاب تازه {name} جان! «{book_title}» منتظرته.",
            ],
            'general': [
                "{name} عزیز، امروز یه کتاب خوب بخون. حتی ۱۰ دقیقه.",
                "کتاب بهترین دوسته {name} جان. امروز با یه کتاب دوست شو.",
                "کتابخانه شهید بهشتی با هر دقیقه مطالعه تو پربارتر می‌شود، {name} جان.",
            ]
        }

        # قوانین توصیه کتاب بر اساس دسته‌بندی
        self.category_rules = {
            'pdf': 'کتاب',
            'audio': 'کتاب صوتی',
        }

        # دسته‌بندی‌های مورد علاقه بر اساس سابقه
        self.preference_weights = {
            'pdf': 1.0,
            'audio': 1.2,
        }

    def get_motivational_message(self, user, activity=None):
        """تولید پیام انگیزشی بر اساس وضعیت کاربر"""
        # بررسی استریک
        if activity:
            streak = activity.current_streak
            if streak >= 30:
                template = random.choice(self.motivational_messages['streak_30'])
            elif streak >= 7:
                template = random.choice(self.motivational_messages['streak_7'])
            elif streak >= 3:
                template = random.choice(self.motivational_messages['streak_3'])
            else:
                template = random.choice(self.motivational_messages['general'])
        else:
            template = random.choice(self.motivational_messages['general'])

        return template.format(name=user.name, book_title='')

    def get_book_recommendations(self, user, limit=5):
        """
        توصیه کتاب بر اساس قوانین شرطی:
        1. کتاب‌هایی که کاربر نخوانده
        2. کتاب‌های با امتیاز بالا
        3. کتاب‌های مشابه کتاب‌های خوانده شده
        4. کتاب‌های جدید
        """
        # کتاب‌های خوانده شده کاربر
        read_books = UserActivity.query.filter_by(
            user_id=user.id, action='read'
        ).all()
        read_book_ids = [a.book_id for a in read_books]

        # کتاب‌های با امتیاز بالا که خوانده نشده‌اند
        high_rated = Book.query.filter(
            Book.type != 'video',
            Book.id.notin_(read_book_ids),
            Book.rating >= 4.0
        ).order_by(Book.rating.desc()).limit(3).all()

        # کتاب‌های جدید
        recent_books = Book.query.filter(
            Book.type != 'video',
            Book.id.notin_(read_book_ids),
            Book.created_at >= datetime.utcnow() - timedelta(days=30)
        ).order_by(Book.created_at.desc()).limit(2).all()

        # ترکیب و حذف تکراری‌ها
        recommendations = []
        seen_ids = set()
        for book in high_rated + recent_books:
            if book.id not in seen_ids:
                recommendations.append(book)
                seen_ids.add(book.id)

        # اگر تعداد کمتر از limit بود، کتاب‌های تصادفی اضافه کن
        if len(recommendations) < limit:
            remaining = Book.query.filter(
                Book.type != 'video',
                Book.id.notin_(read_book_ids + list(seen_ids))
            ).limit(limit - len(recommendations)).all()
            recommendations.extend(remaining)

        return recommendations[:limit]

    def get_user_stats(self, user, today=None):
        """Return persistent statistics derived from recorded foreground reading time."""
        activities = UserActivity.query.filter_by(user_id=user.id).all()
        daily_seconds = {}
        seconds_by_book = {}
        for item in activities:
            seconds = max(
                0,
                int(getattr(item, "reading_seconds", 0) or 0),
                int(item.minutes_read or 0) * 60,
            )
            day = item.activity_date or item.last_activity.date()
            daily_seconds[day] = daily_seconds.get(day, 0) + seconds
            if item.book_id is not None:
                seconds_by_book[item.book_id] = seconds_by_book.get(item.book_id, 0) + seconds

        total_seconds = sum(daily_seconds.values())
        total_minutes = total_seconds // 60
        total_books = sum(1 for seconds in seconds_by_book.values() if seconds > 0)

        active_days = {day for day, seconds in daily_seconds.items() if seconds > 0}
        today = today or datetime.utcnow().date()
        anchor = today if today in active_days else today - timedelta(days=1)
        streak = 0
        if anchor in active_days:
            cursor = anchor
            while cursor in active_days:
                streak += 1
                cursor -= timedelta(days=1)

        completed_books = UserBookProgress.query.filter_by(
            user_id=user.id, is_completed=True
        ).count()
        ratings_count = Rating.query.filter(
            Rating.user_name.in_([user.username, user.name])
        ).count()
        read_at_night = any(
            item.local_hour is not None and 2 <= int(item.local_hour) < 4
            for item in activities
            if int(getattr(item, "reading_seconds", 0) or 0) > 0
            or int(item.minutes_read or 0) > 0
        )

        # XP is reproducible and never increases merely because a page was opened.
        xp = (total_minutes * 2) + (total_books * 25) + (completed_books * 50)

        return {
            'total_books_read': total_books,
            'total_completed_books': completed_books,
            'total_reading_seconds': total_seconds,
            'total_minutes_read': total_minutes,
            'current_streak': streak,
            'total_ratings': ratings_count,
            'read_at_night': read_at_night,
            'xp': xp,
            'badges': self.get_badges(
                user, total_books, streak, total_minutes, ratings_count, read_at_night
            ),
        }

    def get_badges(
        self, user, total_read, streak, total_minutes=0, ratings_count=0, read_at_night=False
    ):
        """Badge definitions mirror the criteria shown in the Flutter app."""
        definitions = [
            ("first_read", total_read >= 1, "شروع‌کننده", "📖"),
            ("read_5", total_read >= 5, "کتاب‌خوان", "📚"),
            ("read_20", total_read >= 20, "کتاب‌خوار", "🍽️"),
            ("read_50", total_read >= 50, "کتاب‌دوست", "💎"),
            ("read_100", total_read >= 100, "افسانه کتاب", "👑"),
            ("minutes_60", total_minutes >= 60, "یک ساعت مطالعه", "⏱️"),
            ("minutes_600", total_minutes >= 600, "ده ساعت مطالعه", "⌛"),
            ("minutes_3000", total_minutes >= 3000, "پنجاه ساعت مطالعه", "🏅"),
            ("minutes_10000", total_minutes >= 10000, "استاد زمان", "🎖️"),
            ("streak_3", streak >= 3, "شروع استمرار", "🔥"),
            ("streak_7", streak >= 7, "هفته طلایی", "⭐"),
            ("streak_30", streak >= 30, "قهرمان ماه", "🏆"),
            ("streak_100", streak >= 100, "صد روز استمرار", "🌟"),
            ("rate_10", ratings_count >= 10, "منتقد", "✍️"),
            ("night_owl", bool(read_at_night), "شب‌زنده‌دار", "🌙"),
        ]
        return [
            {"id": badge_id, "name": name, "icon": icon}
            for badge_id, earned, name, icon in definitions
            if earned
        ]

