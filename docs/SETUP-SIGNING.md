# مفتاح التوقيع الثابت — خطوة سلمان الواحدة

المفتاح الثابت محفوظ خارج هذا المستودع العام تماماً، ولا يُرفع إليه أبداً
(لا المفتاح ولا كلماته). الكود (`android/app/build.gradle.kts`) يقرأ
التوقيع من متغيرات البيئة إن وُجدت، ويرجع للمفتاح المؤقت إن لم توجد.

## خطوة سلمان: إضافة الأسرار الأربعة بنفسه مرة واحدة

في المستودع: **Settings ← Secrets and variables ← Actions ← تبويب
Secrets ← New repository secret**، وأضف:

| الاسم | القيمة |
|---|---|
| `SIGNING_KEYSTORE_BASE64` | محتوى ملف `keystore-base64.txt` الذي سلّمه لك Muse (سطر واحد) |
| `SIGNING_KEYSTORE_PASSWORD` | كلمة المفتاح التي سلّمها لك Muse |
| `SIGNING_KEY_ALIAS` | `smartattendance` |
| `SIGNING_KEY_PASSWORD` | نفس كلمة المفتاح |

لا تلصق القيم في المحادثة أو البريد أو لقطات الشاشة؛ الإدخال مباشرة في
صفحة GitHub. بعد الحفظ لا يمكن عرض قيمة السر مرة أخرى، فاحتفظ بنسخة
احتياطية من المفتاح وكلمته في مكان آمن عندك: فقدانهما يعني استحالة
تحديث التطبيق فوق نفسه مستقبلاً.

## تعديل workflow (بيد سلمان، لعدم منح صلاحية workflows لـClaude)

في `.github/workflows/build-apk.yml` استبدل خطوة توليد المفتاح المؤقت
بهذه الخطوات، وأضف `env` لخطوة البناء:

```yaml
      - name: Prepare fixed signing key
        env:
          SIGNING_KEYSTORE_BASE64: ${{ secrets.SIGNING_KEYSTORE_BASE64 }}
        run: |
          if [ -z "$SIGNING_KEYSTORE_BASE64" ]; then
            echo "SIGNING_KEYSTORE_BASE64 secret is missing" >&2
            exit 1
          fi
          printf '%s' "$SIGNING_KEYSTORE_BASE64" | base64 -d > "$RUNNER_TEMP/release.p12"
          chmod 600 "$RUNNER_TEMP/release.p12"
          echo "SIGNING_KEYSTORE_PATH=$RUNNER_TEMP/release.p12" >> "$GITHUB_ENV"

      - name: Build APK (arm64)
        env:
          SIGNING_KEYSTORE_PASSWORD: ${{ secrets.SIGNING_KEYSTORE_PASSWORD }}
          SIGNING_KEY_ALIAS: ${{ secrets.SIGNING_KEY_ALIAS }}
          SIGNING_KEY_PASSWORD: ${{ secrets.SIGNING_KEY_PASSWORD }}
        run: |
          flutter --version
          flutter pub get
          flutter build apk --release --target-platform android-arm64

      - name: Remove signing key from runner
        if: always()
        run: rm -f "$RUNNER_TEMP/release.p12"
```

الأسرار تمر عبر `env:` فقط، والمفتاح يُفك في `$RUNNER_TEMP` خارج مساحة
العمل ويُحذف دائماً حتى عند فشل البناء. إفشال البناء عند غياب السر أفضل
من الرجوع الصامت لمفتاح مؤقت يكسر سلسلة التحديث.

## الخيار الثاني: بناء محلي

عيّن متغيرات البيئة الأربعة نفسها قبل أمر البناء، والمفتاح يبقى عندك.

## تنبيه الانتقال

أول نسخة بالمفتاح الثابت تحتاج حذف النسخة الحالية (الموقعة بمفتاح مؤقت)
مرة أخيرة، وبعدها كل التحديثات تُثبَّت فوق الحالية دون حذف ودون فقدان
البيانات. تحقق من ثبات البصمة بين نسختين بـ
`apksigner verify --print-certs SmartAttendance2.apk`.
