/// Arithmetic (tabular) Hijri calendar conversion.
///
/// This is the civil/tabular calculation; it can differ by one day from the
/// official Umm al-Qura calendar in some months.
class HijriDate {
  final int year;
  final int month; // 1..12
  final int day;

  const HijriDate(this.year, this.month, this.day);

  static const List<String> monthNamesAr = [
    'محرم',
    'صفر',
    'ربيع الأول',
    'ربيع الآخر',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];

  static const List<String> monthNamesEn = [
    'Muharram',
    'Safar',
    'Rabi al-Awwal',
    'Rabi al-Thani',
    'Jumada al-Ula',
    'Jumada al-Akhirah',
    'Rajab',
    'Shaban',
    'Ramadan',
    'Shawwal',
    'Dhu al-Qadah',
    'Dhu al-Hijjah',
  ];

  factory HijriDate.fromGregorian(DateTime date) {
    // Julian day number for the Gregorian date (at noon-free civil day).
    final y = date.year;
    final m = date.month;
    final d = date.day;
    final a = (14 - m) ~/ 12;
    final y2 = y + 4800 - a;
    final m2 = m + 12 * a - 3;
    final jdn = d +
        ((153 * m2 + 2) ~/ 5) +
        365 * y2 +
        (y2 ~/ 4) -
        (y2 ~/ 100) +
        (y2 ~/ 400) -
        32045;

    // Tabular Islamic calendar (epoch 1 Muharram 1 AH = JDN 1948440).
    var l = jdn - 1948440 + 10632;
    final n = (l - 1) ~/ 10631;
    l = l - 10631 * n + 354;
    final j = ((10985 - l) ~/ 5316) * ((50 * l) ~/ 17719) +
        (l ~/ 5670) * ((43 * l) ~/ 15238);
    l = l -
        ((30 - j) ~/ 15) * ((17719 * j) ~/ 50) -
        (j ~/ 16) * ((15238 * j) ~/ 43) +
        29;
    final month = (24 * l) ~/ 709;
    final day = l - (709 * month) ~/ 24;
    final year = 30 * n + j - 30;
    return HijriDate(year, month, day);
  }

  String formatAr() => '$day ${monthNamesAr[month - 1]} $year هـ';

  String formatEn() => '$day ${monthNamesEn[month - 1]} $year AH';

  String format(bool isArabic) => isArabic ? formatAr() : formatEn();
}
