/* ================= انیمیشن ورود عناصر ================= */
const reveals = document.querySelectorAll('.reveal');

const io = new IntersectionObserver(
  (entries) => {
    entries.forEach((entry, i) => {
      if (entry.isIntersecting) {
        setTimeout(() => entry.target.classList.add('visible'), i * 90);
        io.unobserve(entry.target);
      }
    });
  },
  { threshold: 0.12, rootMargin: '0px 0px -40px 0px' }
);

reveals.forEach((el) => io.observe(el));

/* ================= شمارنده آمار ================= */
const toPersian = (n) => Number(n).toLocaleString('fa-IR');

document.querySelectorAll('[data-count]').forEach((el) => {
  const target = parseInt(el.dataset.count, 10) || 0;
  if (target === 0) {
    el.textContent = '۰';
    return;
  }
  const duration = 1500;
  const start = performance.now();

  const tick = (now) => {
    const p = Math.min((now - start) / duration, 1);
    const eased = 1 - Math.pow(1 - p, 3);
    el.textContent = toPersian(Math.floor(eased * target));
    if (p < 1) requestAnimationFrame(tick);
    else el.textContent = toPersian(target);
  };
  requestAnimationFrame(tick);
});

/* ================= Toast ================= */
const toast = document.getElementById('toast');
let toastTimer;

function showToast(message, icon = '⬇️') {
  if (!toast) return;
  toast.querySelector('.toast-icon').textContent = icon;
  toast.querySelector('.toast-msg').textContent = message;
  toast.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => toast.classList.remove('show'), 3800);
}

/* ================= دکمه دانلود ================= */
document.querySelectorAll('#downloadBtn, #downloadBtn2').forEach((btn) => {
  btn.addEventListener('click', () => {
    showToast('دانلود اپلیکیشن آغاز شد…', '⬇️');

    // به‌روزرسانی تعداد دانلود پس از چند ثانیه
    setTimeout(async () => {
      try {
        const res = await fetch('/api/app-info');
        const data = await res.json();
        const counter = document.querySelector('[data-count]');
        if (counter && typeof data.downloads === 'number') {
          counter.dataset.count = data.downloads;
          counter.textContent = toPersian(data.downloads);
        }
      } catch (_) {}
    }, 3500);
  });
});

/* ================= افکت موس روی کارت‌ها ================= */
document.querySelectorAll('.feature-card').forEach((card) => {
  card.addEventListener('mousemove', (e) => {
    const rect = card.getBoundingClientRect();
    const x = ((e.clientX - rect.left) / rect.width) * 100;
    const y = ((e.clientY - rect.top) / rect.height) * 100;
    card.style.setProperty('--mx', x + '%');
    card.style.setProperty('--my', y + '%');
  });
});

/* ================= سال جاری ================= */
const yearEl = document.getElementById('year');
if (yearEl) yearEl.textContent = new Date().toLocaleDateString('fa-IR', { year: 'numeric' });