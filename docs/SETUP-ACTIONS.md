# تفعيل بناء APK عبر GitHub Actions (مرة واحدة)

صلاحية `workflows` غير ممنوحة لتطبيق Muse في GitHub، فلا يستطيع إنشاء ملفات
`.github/workflows/` بنفسه. لتفعيل البناء مرة واحدة:

1. افتح المستودع على GitHub واختر **Add file ← Create new file**.
2. اكتب المسار: `.github/workflows/build-apk.yml`
3. الصق محتوى الملف `docs/build-apk-workflow.yml` كاملاً ثم **Commit changes**.
4. سيبدأ البناء تلقائياً، وعند نجاحه يظهر `SmartAttendance2.apk` في صفحة **Releases**.
