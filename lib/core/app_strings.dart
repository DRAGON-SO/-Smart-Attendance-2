import 'package:flutter/material.dart';

class AppStrings {
  final bool isAr;
  const AppStrings(this.isAr);

  static AppStrings of(BuildContext context) {
    final code = Localizations.localeOf(context).languageCode;
    return AppStrings(code == 'ar');
  }

  // App identity
  String get appName => isAr ? 'حضور ذكي' : 'Smart Attendance';
  String get appTagline => isAr
      ? 'رصد الحضور والغياب بالتعرف على الوجه'
      : 'AI Face-Recognition Attendance Tracker';

  // Navigation
  String get navHome => isAr ? 'الرئيسية' : 'Home';
  String get navScan => isAr ? 'الرصد' : 'Scan';
  String get navStudents => isAr ? 'الطلاب' : 'Students';
  String get navRecords => isAr ? 'السجل' : 'Records';
  String get settings => isAr ? 'الإعدادات' : 'Settings';

  // Home
  String get welcomeBack => isAr ? 'مرحباً بك' : 'Welcome back';
  String get todaySummary => isAr ? 'ملخص حضور اليوم' : "Today's Summary";
  String get quickActions => isAr ? 'إجراءات سريعة' : 'Quick Actions';
  String get startLiveCamera => isAr ? 'الكاميرا المباشرة' : 'Live Camera';
  String get startLiveCameraDesc => isAr
      ? 'رصد وجوه الطلاب تلقائياً لحظياً'
      : 'Auto-detect & mark faces in real time';
  String get scanVideo => isAr ? 'تحليل فيديو' : 'Scan Video';
  String get scanVideoDesc => isAr
      ? 'تصوير أو اختيار فيديو لرصد الحضور'
      : 'Record or pick a classroom video';
  String get exportPdf => isAr ? 'تصدير PDF' : 'Export PDF';
  String get exportPdfDesc => isAr
      ? 'سجل جاهز للطباعة والمشاركة'
      : 'Print-ready & shareable report';
  String get addStudents => isAr ? 'إضافة طلاب' : 'Add Students';
  String get addStudentsDesc => isAr
      ? 'بالكاميرا أو المعرض أو ملف PDF'
      : 'Camera, gallery or PDF roster';
  String get recentActivity => isAr ? 'أحدث حركات الرصد' : 'Recent Activity';
  String get noActivityYet => isAr
      ? 'لم يتم رصد أي طالب اليوم بعد. ابدأ بالكاميرا أو الفيديو.'
      : 'No students scanned today yet. Start with live camera or video.';
  String get viewAll => isAr ? 'عرض الكل' : 'View all';
  String get attendanceRate => isAr ? 'نسبة الحضور' : 'Attendance Rate';

  // Status labels
  String get totalStudents => isAr ? 'إجمالي الطلاب' : 'Total';
  String get present => isAr ? 'حاضر' : 'Present';
  String get late => isAr ? 'متأخر' : 'Late';
  String get absent => isAr ? 'غائب' : 'Absent';
  String get checkedOut => isAr ? 'منصرف' : 'Checked out';
  String get all => isAr ? 'الكل' : 'All';

  // Scan screen
  String get liveCameraMode => isAr ? 'كاميرا مباشرة' : 'Live Camera';
  String get videoScanMode => isAr ? 'فحص فيديو' : 'Video Scan';
  String get checkInMode => isAr ? 'تسجيل حضور' : 'Check-in';
  String get checkOutMode => isAr ? 'تسجيل انصراف' : 'Check-out';
  String get startScanning => isAr ? 'بدء الرصد' : 'Start Scan';
  String get pauseScanning => isAr ? 'إيقاف مؤقت' : 'Pause';
  String get switchCamera => isAr ? 'تبديل الكاميرا' : 'Switch Camera';
  String get recordVideo => isAr ? 'تصوير فيديو جديد' : 'Record Video';
  String get pickVideo => isAr ? 'اختيار فيديو من الهاتف' : 'Pick Video File';
  String get analyzingVideo => isAr ? 'جاري تحليل إطارات الفيديو...' : 'Analyzing video frames...';
  String get videoComplete => isAr ? 'اكتمل تحليل الفيديو' : 'Video analysis complete';
  String get noFacesRegistered => isAr
      ? 'لا توجد صور وجوه مسجلة للطلاب بعد. أضف صور الطلاب من تبويب (الطلاب) أولاً.'
      : 'No student face photos registered yet. Add student photos in the Students tab first.';
  String get cameraPermissionDenied => isAr
      ? 'يرجى السماح بصلاحية الكاميرا لتشغيل رصد الوجوه.'
      : 'Please grant camera permission to run face recognition.';
  String get aiNotReady => isAr
      ? 'محرك التعرف على الوجه غير مهيأ بعد.'
      : 'Face recognition engine is initializing...';
  String get detectedInSession => isAr ? 'المرصودون الآن' : 'Detected';
  String get unknownFace => isAr ? 'غير مسجل' : 'Unknown';
  String get markedCheckIn => isAr ? 'تم تسجيل حضور' : 'Checked in';
  String get markedLate => isAr ? 'تم تسجيل حضور (متأخر)' : 'Checked in (Late)';
  String get markedCheckOut => isAr ? 'تم تسجيل انصراف' : 'Checked out';
  String get framesScanned => isAr ? 'الإطارات المفحوصة' : 'Frames scanned';
  String get facesFound => isAr ? 'الوجوه المكتشفة' : 'Faces found';
  String get studentsMatched => isAr ? 'الطلاب المتعرف عليهم' : 'Students matched';
  String get stopScan => isAr ? 'إيقاف' : 'Stop';

  // Students screen
  String get studentsTitle => isAr ? 'قائمة الطلاب' : 'Students';
  String get searchStudents => isAr ? 'ابحث بالاسم أو الرقم...' : 'Search by name or ID...';
  String get addStudent => isAr ? 'إضافة طالب' : 'Add Student';
  String get addFromCamera => isAr ? 'التقاط صورة بالكاميرا' : 'Capture with Camera';
  String get addFromGallery => isAr ? 'اختيار صورة من الهاتف' : 'Pick from Gallery';
  String get importFromPdf => isAr ? 'استيراد قائمة من PDF' : 'Import from PDF List';
  String get withFaceData => isAr ? 'مُعرّف بالوجه' : 'Face Ready';
  String get missingPhoto => isAr ? 'بدون صورة' : 'No Photo';
  String get studentName => isAr ? 'اسم الطالب' : 'Student Name';
  String get studentId => isAr ? 'الرقم الأكاديمي / الهوية (اختياري)' : 'Student ID (optional)';
  String get studentGroup => isAr ? 'الصف / الشعبة (اختياري)' : 'Class / Section (optional)';
  String get save => isAr ? 'حفظ' : 'Save';
  String get delete => isAr ? 'حذف' : 'Delete';
  String get edit => isAr ? 'تعديل' : 'Edit';
  String get addMorePhoto => isAr ? 'إضافة صورة إضافية' : 'Add Photo';
  String get photosCount => isAr ? 'صور مرجعية' : 'reference photos';
  String get faceDetectedOk => isAr
      ? 'تم اكتشاف الوجه وحفظ بصمته بنجاح'
      : 'Face detected and embedding saved';
  String get noFaceInPhoto => isAr
      ? 'لم يتم العثور على وجه واضح في الصورة. حاول التقاط صورة أوضح ومواجهة للكاميرا.'
      : 'No clear face found in this photo. Please try a clearer, front-facing photo.';
  String get deleteStudentConfirm => isAr
      ? 'هل أنت متأكد من حذف هذا الطالب وجميع سجلاته وصوره؟'
      : 'Delete this student along with their photos and attendance records?';
  String get noStudentsYet => isAr
      ? 'لا يوجد طلاب مسجلون بعد'
      : 'No students enrolled yet';
  String get noStudentsHint => isAr
      ? 'اضغط زر (+) لإضافة طلاب بالكاميرا أو المعرض أو استيراد قائمة PDF'
      : 'Tap (+) to add students via Camera, Gallery, or PDF list import';
  String get editStudent => isAr ? 'بيانات الطالب' : 'Student Details';
  String get retakePhoto => isAr ? 'التقاط صورة' : 'Take Photo';
  String get pickPhoto => isAr ? 'من المعرض' : 'Gallery';
  String get nameRequired => isAr ? 'يرجى إدخال اسم الطالب' : 'Please enter student name';

  // PDF Import screen
  String get pdfImportTitle => isAr ? 'استيراد الطلاب من PDF' : 'Import Students from PDF';
  String get pdfParsing => isAr ? 'جاري قراءة واستخراج أسماء الطلاب...' : 'Reading & extracting student names...';
  String get pdfParsedCount => isAr ? 'طالب مستخرج' : 'students extracted';
  String get pdfEmpty => isAr
      ? 'لم يتم العثور على نصوص قابلة للاستخراج في ملف PDF. يمكنك إضافة الأسماء يدوياً أو التأكد أن الملف نصي.'
      : 'No extractable text found in this PDF. Ensure the PDF contains selectable text or add names manually.';
  String get pdfReviewHint => isAr
      ? 'راجع الأسماء، ويمكنك تعديل أي اسم أو إضافة صورة وجه لكل طالب مباشرة قبل الحفظ.'
      : 'Review names, edit as needed, and optionally attach face photos before saving.';
  String get saveAllStudents => isAr ? 'حفظ جميع الطلاب' : 'Save All Students';
  String get viewPdfPages => isAr ? 'معاينة صفحات PDF' : 'View PDF Pages';
  String get addRow => isAr ? 'إضافة صف' : 'Add Row';
  String get pickAnotherPdf => isAr ? 'اختيار PDF آخر' : 'Pick Another PDF';

  // Records screen
  String get recordsTitle => isAr ? 'سجل الحضور والغياب' : 'Attendance Log';
  String get checkInTime => isAr ? 'الحضور' : 'Check-in';
  String get checkOutTime => isAr ? 'الانصراف' : 'Check-out';
  String get status => isAr ? 'الحالة' : 'Status';
  String get method => isAr ? 'الطريقة' : 'Method';
  String get methodCamera => isAr ? 'كاميرا' : 'Camera';
  String get methodVideo => isAr ? 'فيديو' : 'Video';
  String get methodManual => isAr ? 'يدوي' : 'Manual';
  String get manualEdit => isAr ? 'تعديل سجل الطالب' : 'Edit Attendance';
  String get clearTime => isAr ? 'مسح الوقت' : 'Clear time';
  String get notes => isAr ? 'ملاحظات' : 'Notes';
  String get notRecorded => isAr ? '--:--' : '--:--';
  String get exportPdfReport => isAr ? 'تصدير سجل PDF' : 'Export PDF Report';
  String get selectDate => isAr ? 'اختر التاريخ' : 'Select Date';

  // PDF Preview / Export
  String get pdfReportTitle => isAr ? 'تقرير الحضور والغياب' : 'Attendance Report';
  String get printPdf => isAr ? 'طباعة' : 'Print';
  String get sharePdf => isAr ? 'مشاركة' : 'Share';
  String get downloadPdf => isAr ? 'تنزيل على الهاتف' : 'Save to Phone';
  String get pdfSavedTo => isAr ? 'تم حفظ الملف في:' : 'Saved to:';
  String get pdfSaveFailed => isAr ? 'تعذر حفظ الملف' : 'Failed to save file';
  String get reportLang => isAr ? 'لغة التقرير' : 'Report Language';
  String get sendToMuse => isAr ? 'إرسال السجل إلى Muse' : 'Send Register to Muse';
  String get sendToMuseHint => isAr
      ? 'يفتح بريدك برسالة جاهزة إلى بريد Muse الخاص بك مع إرفاق السجل، وتكتب أمرك ثم ترسل بنفسك'
      : 'Opens your mail app with a ready message to your own Muse email and the register attached; write your instruction, then send it yourself';
  String get sendToMuseFailed => isAr
      ? 'تعذر فتح تطبيق البريد على هاتفك، تأكد من وجود تطبيق بريد مضبوط ثم حاول مرة أخرى'
      : 'Could not open a mail app on your phone; make sure a mail app is set up, then try again';
  String get exportStudents => isAr ? 'تصدير بيانات الطلاب لمعلم آخر' : 'Export Students for Another Teacher';
  String get importStudents => isAr ? 'استيراد بيانات طلاب من معلم' : 'Import Students from a Teacher';
  String get transferWarning => isAr
      ? 'تنبيه: هذا الملف يحوي صور الطلاب وبصمات وجوههم، فشاركه بحذر وفقط مع معلم يجب أن تكون عنده هذه البيانات'
      : 'Warning: this file contains student photos and face embeddings; share it carefully, only with a teacher who should have this data';
  String get transferExported => isAr ? 'تم تجهيز ملف بيانات الطلاب للمشاركة' : 'Student data file ready to share';
  String transferImported(int added, int skipped) => isAr
      ? 'تم استيراد $added طالباً${skipped > 0 ? ' وتخطي $skipped مكرراً' : ''}، وسيتعرف التطبيق عليهم مباشرة'
      : 'Imported $added students${skipped > 0 ? ', skipped $skipped duplicates' : ''}; the app will recognise them immediately';
  String get transferInvalid => isAr
      ? 'هذا الملف ليس ملف بيانات طلاب يتعرف عليه التطبيق'
      : 'This is not a student data file the app recognises';
  String get archiveTitle => isAr ? 'أرشيف السجلات اليومية' : 'Daily Records Archive';
  String get archiveHint => isAr
      ? 'كل يوم رصد محفوظ بتاريخه وفصله وحصته، ولا يُحذف تلقائياً. اضغط أي يوم لعرضه وتصديره أو إرساله من جديد'
      : 'Every recording day is kept with its date, class and lesson, never auto-deleted. Tap a day to view, export or send it again';
  String get archiveEmpty => isAr ? 'لا توجد أيام رصد محفوظة بعد' : 'No recorded days yet';
  String get checkUpdates => isAr ? 'فحص التحديثات' : 'Check for Updates';
  String get upToDate => isAr ? 'التطبيق محدّث لآخر نسخة' : 'The app is up to date';
  String updateAvailable(int build) => isAr
      ? 'تتوفر نسخة أحدث من التطبيق (build $build)'
      : 'A newer app version is available (build $build)';
  String get updateHint => isAr
      ? 'سيتم تنزيل النسخة الجديدة وتثبيتها فوق الحالية دون حذف بياناتك. ملحوظة: التثبيت فوق الحالي يعمل فقط إن تطابق توقيع النسختين؛ إن رفض الهاتف فاحذف القديمة وثبّت الجديدة'
      : 'The new version will download and install over the current one without deleting your data. Note: in-place install only works if both versions share the same signature; if the phone refuses, uninstall the old one and install the new';
  String get downloadAndInstall => isAr ? 'تنزيل وتثبيت' : 'Download & Install';
  String get updateCheckFailed => isAr
      ? 'تعذر التحقق من التحديثات، تأكد من اتصال الإنترنت وحاول مرة أخرى'
      : 'Could not check for updates; check your internet connection and try again';
  String get downloadingUpdate => isAr ? 'جارٍ تنزيل التحديث…' : 'Downloading update…';
  String get updateInstallFailed => isAr
      ? 'تعذر تنزيل التحديث أو بدء التثبيت، حاول مرة أخرى'
      : 'Could not download the update or start installation, try again';
  String get museEmailTitle => isAr ? 'بريد Muse الخاص بك' : 'Your Muse Email';
  String get museEmailHint => isAr
      ? 'أدخل بريد Muse الخاص بك مرة واحدة، مثل muse-yourname@muse.ai، وسيُحفظ في التطبيق ويمكنك تغييره من الإعدادات'
      : 'Enter your own Muse email once, e.g. muse-yourname@muse.ai; it is saved in the app and can be changed in Settings';
  String get museEmailLabel => isAr ? 'بريد Muse' : 'Muse email';
  String get museEmailInvalid => isAr
      ? 'صيغة البريد غير صحيحة، تأكد منها وحاول مرة أخرى'
      : 'Invalid email format, please check and try again';
  String get cancel => isAr ? 'إلغاء' : 'Cancel';

  // Settings
  String get settingsTitle => isAr ? 'الإعدادات' : 'Settings';
  String get appearanceAndLang => isAr ? 'اللغة والمظهر' : 'Language & Theme';
  String get language => isAr ? 'اللغة' : 'Language';
  String get arabic => isAr ? 'العربية' : 'Arabic';
  String get english => isAr ? 'English' : 'English';
  String get themeMode => isAr ? 'المظهر' : 'Theme';
  String get lightMode => isAr ? 'نهاري' : 'Light';
  String get darkMode => isAr ? 'ليلي' : 'Dark';
  String get systemMode => isAr ? 'تلقائي' : 'System';

  String get institutionInfo => isAr ? 'بيانات المستخدم والجهة' : 'Profile & Institution';
  String get institutionName => isAr ? 'اسم المدرسة / الجامعة / الجهة' : 'School / Institution Name';
  String get teacherName => isAr ? 'اسم المعلم / المشرف' : 'Teacher / Supervisor Name';
  String get className => isAr ? 'اسم الصف / المقرر / الشعبة' : 'Class / Course / Section';

  String get recognitionSettings => isAr ? 'إعدادات الرصد والذكاء الاصطناعي' : 'AI Recognition & Rules';
  String get lateCutoff => isAr ? 'وقت بداية التأخير' : 'Late Arrival Cutoff';
  String get matchThreshold => isAr ? 'دقة مطابقة الوجه' : 'Match Threshold';
  String get matchThresholdHint => isAr
      ? 'القيمة الأعلى أكثر صرامة وأقل عرضة للخطأ'
      : 'Higher values are stricter with fewer false matches';
  String get videoInterval => isAr ? 'فاصل فحص إطارات الفيديو' : 'Video Frame Interval';
  String get secondsUnit => isAr ? 'ثانية' : 's';
  String get aiEngineStatus => isAr ? 'حالة محرك الذكاء الاصطناعي' : 'AI Engine Status';
  String get offlineReady => isAr ? 'جاهز (يعمل دون إنترنت)' : 'Ready (100% Offline)';
  String get embeddingsStored => isAr ? 'البصمات المخزنة' : 'Stored face prints';

  String get dataManagement => isAr ? 'إدارة البيانات' : 'Data Management';
  String get clearTodayLogs => isAr ? 'مسح سجل اليوم' : "Clear Today's Log";
  String get clearAllData => isAr ? 'حذف جميع البيانات والطلاب' : 'Delete All Data';
  String get confirm => isAr ? 'تأكيد' : 'Confirm';
  String get confirmClearToday => isAr
      ? 'هل تريد مسح جميع تسجيلات الحضور والانصراف لهذا اليوم؟'
      : 'Clear all attendance records for today?';
  String get confirmClearAll => isAr
      ? 'سيتم حذف جميع الطلاب وصورهم وسجلات الحضور نهائياً. هل أنت متأكد؟'
      : 'This will permanently delete all students, photos, and attendance logs. Continue?';
  String get savedSuccess => isAr ? 'تم الحفظ بنجاح' : 'Saved successfully';
  String get done => isAr ? 'تم' : 'Done';
  String get processing => isAr ? 'جاري المعالجة...' : 'Processing...';

  // Classes / timetable / account (v2)
  String get classes => isAr ? 'الفصول' : 'Classes';
  String get allClasses => isAr ? 'كل الفصول' : 'All classes';
  String get noClass => isAr ? 'بدون فصل' : 'No class';
  String get selectClassesHint => isAr
      ? 'اختر فصلاً واحداً أو أكثر للرصد والتقارير، أو اتركها على الكل'
      : 'Pick one or more classes for scanning & reports, or keep All';
  String get profession => isAr ? 'المهنة' : 'Profession';
  String get teacher => isAr ? 'معلم' : 'Teacher';
  String get manager => isAr ? 'مدير' : 'Manager';
  String get deputy => isAr ? 'وكيل' : 'Deputy';
  String get customProfession =>
      isAr ? 'أخرى (كتابة يدوية)' : 'Other (type manually)';
  String get professionCustomHint => isAr
      ? 'اكتب المهنة كما تريد ظهورها'
      : 'Type the profession as it should appear';
  String get subject => isAr ? 'المادة التي تدرسها' : 'Subject taught';
  String get timetable => isAr ? 'جدول الحصص' : 'Timetable';
  String get addLesson => isAr ? 'إضافة حصة' : 'Add lesson';
  String get todayLessons => isAr ? 'حصص اليوم' : "Today's lessons";
  String get noLessonsToday => isAr
      ? 'لا توجد حصص مجدولة اليوم. أضف جدولك من الإعدادات.'
      : 'No lessons scheduled today. Add your timetable in Settings.';
  String get lessonDay => isAr ? 'اليوم' : 'Day';
  String get lessonClass => isAr ? 'الفصل' : 'Class';
  String get lessonSubject => isAr ? 'المادة' : 'Subject';
  String get lessonStart => isAr ? 'من' : 'From';
  String get lessonEnd => isAr ? 'إلى' : 'To';
  String get lessonPeriod => isAr ? 'رقم الحصة' : 'Lesson number';
  String get periodAuto => isAr ? 'تلقائي حسب الترتيب' : 'Automatic by order';
  String periodLabel(int n) => isAr ? 'الحصة $n' : 'Lesson $n';
  String get currentLesson => isAr ? 'الحصة الحالية' : 'Current lesson';
  String get editLesson => isAr ? 'تعديل الحصة' : 'Edit lesson';
  String get schoolLogo => isAr ? 'شعار المدرسة' : 'School logo';
  String get addSchoolLogo =>
      isAr ? 'إضافة شعار المدرسة (PNG أو JPG)' : 'Add school logo (PNG or JPG)';
  String get changeSchoolLogo =>
      isAr ? 'تغيير شعار المدرسة' : 'Change school logo';
  String get removeSchoolLogo =>
      isAr ? 'إزالة الشعار والرجوع للافتراضي' : 'Remove logo, use default';
  String get schoolLogoHint => isAr
      ? 'يظهر الشعار في تقارير PDF والصورة. PNG بخلفية شفافة يعطي أفضل نتيجة.'
      : 'The logo appears in PDF and image reports. A transparent PNG looks best.';
  String get logoSaved => isAr ? 'تم حفظ شعار المدرسة' : 'School logo saved';
  String get exportExcel => isAr ? 'تصدير Excel' : 'Export Excel';
  String get exportImage => isAr ? 'تصدير صورة' : 'Export image';
  String get exportReport => isAr ? 'تصدير السجل' : 'Export report';
  String get hijriDate => isAr ? 'التاريخ الهجري' : 'Hijri date';
  String get gregorianDate => isAr ? 'التاريخ الميلادي' : 'Gregorian date';
  String get extractPhotosFromPdf => isAr
      ? 'استخراج صور الوجوه من PDF'
      : 'Extract face photos from PDF';
  String get extractingPhotos => isAr
      ? 'جاري استخراج صور الوجوه من صفحات PDF...'
      : 'Extracting face photos from PDF pages...';
  String get importClassName => isAr
      ? 'اسم الفصل لهؤلاء الطلاب'
      : 'Class name for these students';
  String get photosExtracted => isAr ? 'صورة وجه مستخرجة' : 'face photos extracted';
  String get noFacesInPdf => isAr
      ? 'لم يتم العثور على وجوه واضحة في صفحات PDF'
      : 'No clear faces found in the PDF pages';

  String weekdayName(int weekday) {
    const ar = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    const en = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final idx = (weekday - 1).clamp(0, 6);
    return isAr ? ar[idx] : en[idx];
  }

  String professionName(String key) => switch (key.trim()) {
        'teacher' => teacher,
        'manager' => manager,
        'deputy' => deputy,
        '' => teacher,
        final custom => custom, // free-typed profession, shown as written
      };
}
