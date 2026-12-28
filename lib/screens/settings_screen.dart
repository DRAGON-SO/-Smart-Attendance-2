import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_strings.dart';
import '../models/models.dart';
import '../core/app_theme.dart';
import '../services/update_service.dart';
import '../state/app_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _instCtrl;
  late TextEditingController _teacherCtrl;
  late TextEditingController _classCtrl;
  late TextEditingController _subjectCtrl;
  late TextEditingController _museEmailCtrl;
  String _profession = 'teacher';
  late TextEditingController _professionCtrl;

  @override
  void initState() {
    super.initState();
    final p = context.read<AppProvider>();
    _instCtrl = TextEditingController(text: p.institutionName);
    _teacherCtrl = TextEditingController(text: p.teacherName);
    _classCtrl = TextEditingController(text: p.className);
    _subjectCtrl = TextEditingController(text: p.subject);
    _museEmailCtrl = TextEditingController(text: p.museEmail);
    const presets = {'teacher', 'manager', 'deputy'};
    _profession = presets.contains(p.profession) ? p.profession : 'custom';
    _professionCtrl = TextEditingController(
        text: _profession == 'custom' ? p.profession : '');
  }

  @override
  void dispose() {
    _instCtrl.dispose();
    _teacherCtrl.dispose();
    _classCtrl.dispose();
    _subjectCtrl.dispose();
    _museEmailCtrl.dispose();
    _professionCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final s = AppStrings.of(context);
    await context.read<AppProvider>().updateProfile(
          institutionName: _instCtrl.text,
          teacherName: _teacherCtrl.text,
          className: _classCtrl.text,
          profession: _profession == 'custom'
              ? (_professionCtrl.text.trim().isEmpty
                  ? 'teacher'
                  : _professionCtrl.text.trim())
              : _profession,
          subject: _subjectCtrl.text,
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.savedSuccess), backgroundColor: AppColors.present),
      );
    }
  }


  Future<void> _saveMuseEmail() async {
    final s = AppStrings.of(context);
    final ok =
        await context.read<AppProvider>().setMuseEmail(_museEmailCtrl.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? s.savedSuccess : s.museEmailInvalid),
        backgroundColor: ok ? AppColors.present : AppColors.absent,
      ),
    );
  }

  Future<void> _addLesson(AppProvider provider, [TimetableEntry? existing]) async {
    final s = AppStrings.of(context);
    var weekday = existing?.weekday ?? DateTime.now().weekday;
    final classCtrl = TextEditingController(
        text: existing?.className ?? provider.classNames.firstOrNull ?? '');
    final subjectCtrl =
        TextEditingController(text: existing?.subject ?? provider.subject);
    var period = existing?.period ?? 0;
    var start = existing != null
        ? TimeOfDay(
            hour: existing.startMinutes ~/ 60,
            minute: existing.startMinutes % 60)
        : const TimeOfDay(hour: 7, minute: 0);
    var end = existing != null
        ? TimeOfDay(
            hour: existing.endMinutes ~/ 60, minute: existing.endMinutes % 60)
        : const TimeOfDay(hour: 7, minute: 45);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? s.addLesson : s.editLesson),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: weekday,
                  decoration: InputDecoration(labelText: s.lessonDay),
                  items: [7, 1, 2, 3, 4, 5, 6]
                      .map((d) => DropdownMenuItem(
                            value: d,
                            child: Text(s.weekdayName(d)),
                          ))
                      .toList(),
                  onChanged: (v) => setLocal(() => weekday = v ?? weekday),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: period,
                  decoration: InputDecoration(labelText: s.lessonPeriod),
                  items: [
                    DropdownMenuItem(value: 0, child: Text(s.periodAuto)),
                    for (var n = 1; n <= 10; n++)
                      DropdownMenuItem(value: n, child: Text(s.periodLabel(n))),
                  ],
                  onChanged: (v) => setLocal(() => period = v ?? 0),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: classCtrl,
                  decoration: InputDecoration(labelText: s.lessonClass),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: subjectCtrl,
                  decoration: InputDecoration(labelText: s.lessonSubject),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showTimePicker(
                              context: ctx, initialTime: start);
                          if (picked != null) setLocal(() => start = picked);
                        },
                        child: Text('${s.lessonStart}: ${start.format(ctx)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showTimePicker(
                              context: ctx, initialTime: end);
                          if (picked != null) setLocal(() => end = picked);
                        },
                        child: Text('${s.lessonEnd}: ${end.format(ctx)}'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(s.cancel)),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(s.save)),
          ],
        ),
      ),
    );
    if (ok == true) {
      final entry = TimetableEntry(
        id: existing?.id ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        weekday: weekday,
        className: classCtrl.text.trim(),
        subject: subjectCtrl.text.trim(),
        startMinutes: start.hour * 60 + start.minute,
        endMinutes: end.hour * 60 + end.minute,
        period: period,
      );
      if (existing == null) {
        await provider.addTimetableEntry(entry);
      } else {
        await provider.updateTimetableEntry(entry);
      }
    }
    classCtrl.dispose();
    subjectCtrl.dispose();
  }

  Future<void> _pickSchoolLogo(AppProvider provider) async {
    final s = AppStrings.of(context);
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg'],
    );
    final path = result?.files.single.path;
    if (path == null || !mounted) return;
    await provider.setSchoolLogo(path);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.logoSaved), backgroundColor: AppColors.present),
      );
    }
  }

  Future<void> _pickCutoff(AppProvider provider) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: provider.lateCutoffTime,
    );
    if (picked != null) {
      await provider.setLateCutoffTime(picked);
    }
  }

  Future<void> _confirmAction({
    required String title,
    required String message,
    required Future<void> Function() onConfirm,
  }) async {
    final s = AppStrings.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.absent, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.confirm),
          ),
        ],
      ),
    );
    if (ok == true) {
      await onConfirm();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.done), backgroundColor: AppColors.primary),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final provider = context.watch<AppProvider>();
    final cs = Theme.of(context).colorScheme;
    final cutoffStr = provider.lateCutoffTime.format(context);

    return Scaffold(
      appBar: AppBar(title: Text(s.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
        children: [
          // Language & Theme
          _SectionTitle(title: s.appearanceAndLang),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.language, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(value: 'ar', label: Text(s.arabic)),
                      ButtonSegment(value: 'en', label: Text(s.english)),
                    ],
                    selected: {provider.languageCode},
                    onSelectionChanged: (sel) => provider.setLanguage(sel.first),
                  ),
                  const SizedBox(height: 16),
                  Text(s.themeMode, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  const SizedBox(height: 8),
                  SegmentedButton<ThemeMode>(
                    segments: [
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: const Icon(Icons.light_mode_outlined, size: 17),
                        label: Text(s.lightMode),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: const Icon(Icons.dark_mode_outlined, size: 17),
                        label: Text(s.darkMode),
                      ),
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: const Icon(Icons.brightness_auto_outlined, size: 17),
                        label: Text(s.systemMode),
                      ),
                    ],
                    selected: {provider.themeMode},
                    onSelectionChanged: (sel) => provider.setThemeMode(sel.first),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // Institution & Teacher Profile
          _SectionTitle(title: s.institutionInfo),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _instCtrl,
                    decoration: InputDecoration(
                      labelText: s.institutionName,
                      prefixIcon: const Icon(Icons.school_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _teacherCtrl,
                    decoration: InputDecoration(
                      labelText: s.teacherName,
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _profession,
                    decoration: InputDecoration(
                      labelText: s.profession,
                      prefixIcon: const Icon(Icons.work_outline_rounded),
                    ),
                    items: [
                      DropdownMenuItem(value: 'teacher', child: Text(s.teacher)),
                      DropdownMenuItem(value: 'manager', child: Text(s.manager)),
                      DropdownMenuItem(value: 'deputy', child: Text(s.deputy)),
                      DropdownMenuItem(
                          value: 'custom', child: Text(s.customProfession)),
                    ],
                    onChanged: (v) =>
                        setState(() => _profession = v ?? 'teacher'),
                  ),
                  if (_profession == 'custom') ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _professionCtrl,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: s.profession,
                        hintText: s.professionCustomHint,
                        prefixIcon: const Icon(Icons.edit_outlined),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: _subjectCtrl,
                    decoration: InputDecoration(
                      labelText: s.subject,
                      prefixIcon: const Icon(Icons.menu_book_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _classCtrl,
                    decoration: InputDecoration(
                      labelText: s.className,
                      prefixIcon: const Icon(Icons.class_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _saveProfile,
                    icon: const Icon(Icons.save_rounded),
                    label: Text(s.save),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),



          _SectionTitle(title: s.checkUpdates),
          Card(
            child: ListTile(
              leading: Icon(Icons.system_update_rounded, color: cs.primary),
              title: Text(s.checkUpdates,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(s.updateHint,
                  style: const TextStyle(fontSize: 11.5)),
              trailing: ElevatedButton.icon(
                onPressed: () =>
                    UpdateService.checkAndPrompt(context, manual: true),
                icon: const Icon(Icons.system_update_rounded, size: 18),
                label: Text(s.checkUpdates),
              ),
              onTap: () =>
                  UpdateService.checkAndPrompt(context, manual: true),
            ),
          ),

          const SizedBox(height: 18),

          // User's own Muse email (register is sent to it from his mail app)
          _SectionTitle(title: s.museEmailTitle),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.museEmailHint,
                    style: TextStyle(
                        fontSize: 11.5, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _museEmailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: s.museEmailLabel,
                      hintText: 'muse-yourname@muse.ai',
                      prefixIcon: const Icon(Icons.alternate_email_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    onPressed: _saveMuseEmail,
                    icon: const Icon(Icons.save_rounded),
                    label: Text(s.save),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // School logo (custom PNG/JPG, shown in reports)
          _SectionTitle(title: s.schoolLogo),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: provider.schoolLogoPath != null
                        ? Image.file(
                            File(provider.schoolLogoPath!),
                            height: 72,
                            cacheHeight: 216,
                            errorBuilder: (_, __, ___) => Image.asset(
                                'assets/logo.png',
                                height: 72),
                          )
                        : Image.asset('assets/logo.png', height: 72),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.schoolLogoHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 11.5, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () => _pickSchoolLogo(provider),
                    icon: const Icon(Icons.image_outlined),
                    label: Text(provider.schoolLogoPath == null
                        ? s.addSchoolLogo
                        : s.changeSchoolLogo),
                  ),
                  if (provider.schoolLogoPath != null)
                    TextButton.icon(
                      onPressed: provider.clearSchoolLogo,
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: Text(s.removeSchoolLogo),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // Weekly timetable
          _SectionTitle(title: s.timetable),
          Card(
            child: Column(
              children: [
                if (provider.timetable.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      s.noLessonsToday,
                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                    ),
                  )
                else
                  ...([...provider.timetable]
                        ..sort((a, b) {
                          final d = ((a.weekday + 1) % 7)
                              .compareTo((b.weekday + 1) % 7);
                          return d != 0
                              ? d
                              : a.startMinutes.compareTo(b.startMinutes);
                        }))
                      .map((lesson) {
                    String fmt(int minutes) => TimeOfDay(
                          hour: minutes ~/ 60,
                          minute: minutes % 60,
                        ).format(context);
                    return ListTile(
                      leading: Icon(Icons.schedule_rounded, color: cs.primary),
                      onTap: () => _addLesson(provider, lesson),
                      title: Text(
                        '${s.weekdayName(lesson.weekday)} • ${s.periodLabel(provider.periodOf(lesson))} • ${[
                          if (lesson.subject.isNotEmpty) lesson.subject,
                          if (lesson.className.isNotEmpty) lesson.className,
                        ].join(' • ')}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                      subtitle: Text(
                          '${fmt(lesson.startMinutes)} - ${fmt(lesson.endMinutes)}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () =>
                            provider.deleteTimetableEntry(lesson.id),
                      ),
                    );
                  }),
                const Divider(),
                ListTile(
                  leading: Icon(Icons.add_rounded, color: cs.primary),
                  title: Text(s.addLesson,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () => _addLesson(provider),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // AI Recognition & Attendance Rules
          _SectionTitle(title: s.recognitionSettings),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.schedule_rounded, color: cs.primary),
                    title: Text(s.lateCutoff, style: const TextStyle(fontWeight: FontWeight.w700)),
                    trailing: FilledButton.tonal(
                      onPressed: () => _pickCutoff(provider),
                      child: Text(cutoffStr, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const Divider(),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(s.matchThreshold, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                      Text(
                        '${(provider.matchThreshold * 100).round()}%',
                        style: TextStyle(fontWeight: FontWeight.w700, color: cs.primary),
                      ),
                    ],
                  ),
                  Slider(
                    value: provider.matchThreshold,
                    min: 0.45,
                    max: 0.85,
                    divisions: 16,
                    onChanged: (v) => provider.setMatchThreshold(v),
                  ),
                  Text(
                    s.matchThresholdHint,
                    style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(s.videoInterval, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                      Text(
                        '${provider.videoIntervalSeconds.toStringAsFixed(1)} ${s.secondsUnit}',
                        style: TextStyle(fontWeight: FontWeight.w700, color: cs.primary),
                      ),
                    ],
                  ),
                  Slider(
                    value: provider.videoIntervalSeconds,
                    min: 0.5,
                    max: 4.0,
                    divisions: 7,
                    onChanged: (v) => provider.setVideoIntervalSeconds(v),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // Offline AI Status
          _SectionTitle(title: s.aiEngineStatus),
          Card(
            child: ListTile(
              leading: Icon(
                provider.faceService.isReady ? Icons.verified_user_rounded : Icons.hourglass_top_rounded,
                color: provider.faceService.isReady ? AppColors.present : AppColors.late,
              ),
              title: Text(
                provider.faceService.isReady ? s.offlineReady : s.aiNotReady,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              subtitle: Text(
                'MobileFaceNet ${provider.faceService.inputSize}x${provider.faceService.inputSize} • ${s.embeddingsStored}: ${provider.totalEmbeddingsCount}',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ),
          ),

          const SizedBox(height: 18),

          // Data Management
          _SectionTitle(title: s.dataManagement),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.event_busy_outlined, color: AppColors.late),
                  title: Text(s.clearTodayLogs, style: const TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () => _confirmAction(
                    title: s.clearTodayLogs,
                    message: s.confirmClearToday,
                    onConfirm: provider.clearTodayRecords,
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.delete_forever_outlined, color: AppColors.absent),
                  title: Text(
                    s.clearAllData,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.absent),
                  ),
                  onTap: () => _confirmAction(
                    title: s.clearAllData,
                    message: s.confirmClearAll,
                    onConfirm: provider.clearAllData,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 26),
          // Developer signature (shown in the app only, not in exports)
          Center(
            child: Text(
              'مطور البرنامج Mr_Salman',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
