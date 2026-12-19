# نظام ادارة حجوزات عيادة الفيروز

مشروع مستقل: Flutter + FastAPI + MongoDB

حالياً جاهز: **واجهة الكول سنتر**.

## الحسابات التجريبية

| المستخدم | اسم الدخول | كلمة المرور |
|---|---|---|
| كول سنتر | `callcenter` | `123456` |
| استقبال | `reception` | `123456` |

## تشغيل الـ Backend

1. شغّل MongoDB على `localhost:27017`
2. من مجلد `backend`:

```bash
python -m venv .venv
.\.venv\Scripts\activate
pip install -r requirements.txt
python seed.py
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

- Docs: http://127.0.0.1:8000/docs
- Health: http://127.0.0.1:8000/health

## تشغيل الـ Flutter

```bash
cd frontend
flutter pub get
flutter run -d windows
```

أو:

الإنتاج يستخدم افتراضياً: `https://crm.alfayrozdent.com`

للتطوير المحلي:

```bash
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

## تدفق العمل (كول سنتر)

1. تسجيل دخول `callcenter`
2. عرض الحجوزات + الإحصائيات الحية
3. إنشاء/تعديل حجز (اسم، هاتف، محافظة، مصدر، تاريخ الحضور)
4. تبويب تواصل مع الزبائن (واتساب)
