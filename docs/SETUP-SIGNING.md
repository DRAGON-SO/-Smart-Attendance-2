# مفتاح التوقيع الثابت — خطوات سلمان مرة واحدة

المفتاح الثابت محفوظ خارج هذا المستودع العام تماماً، ولا يُرفع إليه أبداً
(لا المفتاح ولا كلماته). الكود يقرأ التوقيع من أسرار GitHub Actions إن
وُجدت، ويرجع للمفتاح المؤقت إن لم توجد.

## الخيار الآمن: أسرار GitHub Actions (يضيفها سلمان بنفسه)

في المستودع: **Settings ← Secrets and variables ← Actions ← New repository secret**
وأضف أربعة أسرار:

| الاسم | القيمة |
|---|---|
| `SIGNING_KEYSTORE_BASE64` | محتوى ملف `keystore-base64.txt` الذي سلّمه لك Muse |
| `SIGNING_KEYSTORE_PASSWORD` | كلمة المفتاح التي سلّمها لك Muse |
| `SIGNING_KEY_ALIAS` | `smartattendance` |
| `SIGNING_KEY_PASSWORD` | نفس كلمة المفتاح |

ثم في ملف `.github/workflows/build-apk.yml` أضف قبل خطوة بناء Flutter:

```yaml
      - name: Decode fixed signing key
        if: ${{ secrets.SIGNING_KEYSTORE_BASE64 != '' }}
        env:
          SIGNING_KEYSTORE_BASE64: ${{ secrets.SIGNING_KEYSTORE_BASE64 }}
        run: |
          echo "$SIGNING_KEYSTORE_BASE64" | base64 -d > "$RUNNER_TEMP/release.p12"
          echo "SIGNING_KEYSTORE_PATH=$RUNNER_TEMP/release.p12" >> "$GITHUB_ENV"
          echo "SIGNING_KEYSTORE_PASSWORD=${{ secrets.SIGNING_KEYSTORE_PASSWORD }}" >> "$GITHUB_ENV"
          echo "SIGNING_KEY_ALIAS=${{ secrets.SIGNING_KEY_ALIAS }}" >> "$GITHUB_ENV"
          echo "SIGNING_KEY_PASSWORD=${{ secrets.SIGNING_KEY_PASSWORD }}" >> "$GITHUB_ENV"
```

## الخيار الثاني: بناء محلي

احتفظ بملف المفتاح وكلمته في مكان آمن عندك، وعند البناء محلياً عيّن
متغيرات البيئة `SIGNING_KEYSTORE_PATH` و`SIGNING_KEYSTORE_PASSWORD`
و`SIGNING_KEY_ALIAS` و`SIGNING_KEY_PASSWORD` قبل أمر البناء.

## تنبيه مهم

أول نسخة موقعة بالمفتاح الثابت تحتاج حذف النسخة الحالية (الموقعة بمفتاح
مؤقت) مرة أخيرة، وبعدها كل التحديثات تُثبَّت فوق الحالية دون حذف ودون
فقدان البيانات. احتفظ بنسخة احتياطية من المفتاح وكلمته: فقدانهما يعني
استحالة تحديث التطبيق فوق نفسه مستقبلاً.
