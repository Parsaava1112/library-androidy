from datetime import datetime
from flask_sqlalchemy import SQLAlchemy

# ==================== نمونه دیتابیس ====================
db = SQLAlchemy()


# ==================== کاربران ====================
class User(db.Model):
    __tablename__ = 'users'
    id = db.Column(db.Integer, primary_key=True)
    username = db.Column(db.String(80), unique=True, nullable=False, index=True)
    name = db.Column(db.String(100), nullable=False)
    password_hash = db.Column(db.String(255), nullable=False)
    role = db.Column(db.String(20), nullable=False, default='user')
    avatar_seed = db.Column(db.String(100))
    avatar_style = db.Column(db.String(50))
    avatar_url = db.Column(db.String(500))
    bio = db.Column(db.Text)
    theme_preference = db.Column(db.String(20))
    created_at = db.Column(db.DateTime, default=datetime.utcnow)

    def set_password(self, password):
        from werkzeug.security import generate_password_hash
        self.password_hash = generate_password_hash(password, method='pbkdf2:sha256')

    def check_password(self, password):
        from werkzeug.security import check_password_hash
        if not self.password_hash or self.password_hash == 'RESET_REQUIRED':
            return False
        try:
            return check_password_hash(self.password_hash, password)
        except (ValueError, TypeError):
            return False

    def to_dict(self):
        return {
            'id': self.id,
            'username': self.username,
            'name': self.name,
            'role': self.role,
            'avatar_seed': self.avatar_seed,
            'avatar_style': self.avatar_style,
            'avatar_url': self.avatar_url,
            'bio': self.bio,
            'theme_preference': self.theme_preference,
        }


# ==================== کتاب‌ها ====================
class Book(db.Model):
    __tablename__ = 'books'
    id = db.Column(db.Integer, primary_key=True)
    title = db.Column(db.String(200), nullable=False)
    author = db.Column(db.String(200))
    description = db.Column(db.Text)
    extracted_text = db.Column(db.Text)
    # مدیر کتابخانه خلاصه را به‌صورت PDF مستقل بارگذاری می‌کند.
    summary_pdf_path = db.Column(db.String(500))
    summary_text = db.Column(db.Text)
    cover_url = db.Column(db.String(500))
    cover_path = db.Column(db.String(500))
    file_url = db.Column(db.String(500))
    file_path = db.Column(db.String(500))
    file_size = db.Column(db.Integer, default=0)
    type = db.Column(db.String(20), nullable=False)  # pdf, audio
    category = db.Column(db.String(100))
    language = db.Column(db.String(20), default='fa')  # 👈 جدید: fa, en
    level = db.Column(db.String(20))  # 👈 جدید: beginner, elementary, intermediate, upper, advanced
    rating = db.Column(db.Float, default=0.0)
    rating_count = db.Column(db.Integer, default=0)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)
    audio_episodes = db.relationship(
        'AudioEpisode',
        backref='book',
        lazy=True,
        cascade='all, delete-orphan',
        order_by='AudioEpisode.episode_number',
    )

    def to_dict(self):
        episodes = self.audio_episodes if self.type == 'audio' else []
        return {
            'id': self.id,
            'title': self.title,
            'author': self.author,
            'description': self.description,
            'has_extracted_text': bool(self.extracted_text),
            'has_summary_pdf': bool(self.summary_pdf_path) if self.type != 'audio' else False,
            'summary_pdf_url': (f'/api/books/{self.id}/summary-pdf' if self.summary_pdf_path and self.type != 'audio' else None),
            'cover_url': self.cover_url,
            'file_url': self.file_url,
            'file_size': self.file_size,
            'type': self.type,
            'category': self.category,
            'language': self.language,
            'level': self.level,
            'rating': self.rating,
            'rating_count': self.rating_count,
            'episodes_count': len(episodes),
            'total_duration_seconds': sum((episode.duration_seconds or 0) for episode in episodes),
        }


# ==================== قسمت‌های کتاب صوتی ====================
class AudioEpisode(db.Model):
    __tablename__ = 'audio_episodes'
    id = db.Column(db.Integer, primary_key=True)
    book_id = db.Column(db.Integer, db.ForeignKey('books.id', ondelete='CASCADE'), nullable=False, index=True)
    episode_number = db.Column(db.Integer, nullable=False)
    title = db.Column(db.String(200), nullable=False)
    description = db.Column(db.Text)
    file_url = db.Column(db.String(500), nullable=False)
    file_path = db.Column(db.String(500), nullable=False)
    file_size = db.Column(db.Integer, default=0)
    duration_seconds = db.Column(db.Integer, default=0)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)
    __table_args__ = (db.UniqueConstraint('book_id', 'episode_number', name='uq_audio_book_episode_number'),)

    def to_dict(self):
        return {
            'id': self.id,
            'server_id': self.id,
            'book_id': self.book_id,
            'episode_number': self.episode_number,
            'title': self.title,
            'description': self.description or '',
            'file_url': self.file_url,
            'file_size': self.file_size or 0,
            'file_extension': (self.file_path.rsplit('.', 1)[-1].lower() if '.' in (self.file_path or '') else 'mp3'),
            'duration_seconds': self.duration_seconds or 0,
            'created_at': self.created_at.isoformat() if self.created_at else None,
        }


# ==================== امتیازات ====================
class Rating(db.Model):
    __tablename__ = 'ratings'
    id = db.Column(db.Integer, primary_key=True)
    book_id = db.Column(db.Integer, db.ForeignKey('books.id'), nullable=False)
    user_name = db.Column(db.String(100), nullable=False)
    rating = db.Column(db.Float, nullable=False)
    comment = db.Column(db.Text)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)

    def to_dict(self):
        return {
            'id': self.id,
            'book_id': self.book_id,
            'user_name': self.user_name,
            'rating': self.rating,
            'comment': self.comment,
            'created_at': self.created_at.isoformat(),
        }


# ==================== فعالیت‌های کاربر ====================
class UserActivity(db.Model):
    __tablename__ = 'user_activities'
    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False)
    book_id = db.Column(db.Integer, db.ForeignKey('books.id'))
    action = db.Column(db.String(20))  # read, listen, watch, complete
    minutes_read = db.Column(db.Integer, default=0)
    reading_seconds = db.Column(db.Integer, nullable=False, default=0)
    activity_date = db.Column(db.Date, nullable=True, index=True)
    # Hour reported by the reader device (local clock) for time-based badges.
    local_hour = db.Column(db.Integer, nullable=True)
    current_streak = db.Column(db.Integer, default=1)
    last_activity = db.Column(db.DateTime, default=datetime.utcnow)

    def to_dict(self):
        return {
            'id': self.id,
            'user_id': self.user_id,
            'book_id': self.book_id,
            'action': self.action,
            'minutes_read': self.minutes_read,
            'reading_seconds': self.reading_seconds or 0,
            'activity_date': self.activity_date.isoformat() if self.activity_date else None,
            'local_hour': self.local_hour,
            'current_streak': self.current_streak,
            'last_activity': self.last_activity.isoformat(),
        }


# ==================== حلقه‌های مطالعه ====================
class ReadingCircle(db.Model):
    __tablename__ = 'reading_circles'
    id = db.Column(db.Integer, primary_key=True)
    name = db.Column(db.String(100), nullable=False)
    description = db.Column(db.Text)
    book_id = db.Column(db.Integer, db.ForeignKey('books.id'))
    created_by = db.Column(db.Integer, db.ForeignKey('users.id'))
    created_at = db.Column(db.DateTime, default=datetime.utcnow)

    members = db.relationship(
        'CircleMember',
        backref='circle',
        lazy=True,
        cascade='all, delete-orphan',
    )


class CircleMember(db.Model):
    __tablename__ = 'circle_members'
    id = db.Column(db.Integer, primary_key=True)
    circle_id = db.Column(
        db.Integer,
        db.ForeignKey('reading_circles.id'),
        nullable=False,
    )
    user_id = db.Column(
        db.Integer,
        db.ForeignKey('users.id'),
        nullable=False,
    )
    joined_at = db.Column(db.DateTime, default=datetime.utcnow)
    progress = db.Column(db.Float, default=0.0)


# ==================== توکن‌های FCM ====================
class FcmToken(db.Model):
    __tablename__ = 'fcm_tokens'
    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(
        db.Integer,
        db.ForeignKey('users.id'),
        nullable=False,
    )
    token = db.Column(db.String(500), nullable=False, unique=True)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)

class UserBookProgress(db.Model):
    __tablename__ = 'user_book_progress'
    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, index=True)
    book_id = db.Column(db.Integer, db.ForeignKey('books.id'), nullable=False, index=True)
    current_page = db.Column(db.Integer, nullable=False, default=1)
    total_pages = db.Column(db.Integer, nullable=False, default=0)
    is_completed = db.Column(db.Boolean, nullable=False, default=False)
    updated_at = db.Column(db.DateTime, default=datetime.utcnow, onupdate=datetime.utcnow)
    __table_args__ = (db.UniqueConstraint('user_id', 'book_id', name='uq_user_book_progress'),)


class ActivityEvent(db.Model):
    """Idempotency keys prevent duplicate time credit when the mobile client retries."""
    __tablename__ = 'activity_events'
    event_id = db.Column(db.String(64), primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, index=True)
    created_at = db.Column(db.DateTime, default=datetime.utcnow, nullable=False)
