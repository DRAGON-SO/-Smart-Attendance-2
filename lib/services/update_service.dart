import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_strings.dart';

/// In-app update check against GitHub Releases of the app's own repo.
///
/// Installing over the current app works because every release since
/// build-23 is signed with the same fixed release key (stored as CI
/// secrets). Android keeps app data on an in-place update.
class UpdateService {
  /// GitHub Actions run number this build is released as.
  /// Releases are tagged build-N; a higher N means a newer version.
  /// MUST be bumped to the next run number before every push that
  /// publishes a release, otherwise the installed app keeps offering
  /// its own release as an update (the build-23 loop: constant was
  /// 20 while the latest release was build-23).
  static const int currentReleaseBuild = 24;

  static const String _latestReleaseUrl =
      'https://api.github.com/repos/DRAGON-SO/-Smart-Attendance-2/releases/latest';
  static const MethodChannel _mediaChannel =
      MethodChannel('com.smartattendance/media');

  /// True when the last check could not reach GitHub at all, so the
  /// UI can say "check failed" instead of wrongly claiming up-to-date.
  static bool lastCheckFailed = false;

  static Future<({int build, String downloadUrl, String tag})?>
      checkForUpdate() async {
    lastCheckFailed = false;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(Uri.parse(_latestReleaseUrl));
      request.headers.set(HttpHeaders.acceptHeader,
          'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, 'SmartAttendance2');
      final response = await request.close();
      if (response.statusCode != 200) {
        lastCheckFailed = true;
        return null;
      }
      final body = await response.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final tag = json['tag_name'] as String? ?? '';
      final match = RegExp(r'build-(\d+)').firstMatch(tag);
      if (match == null) return null;
      final build = int.parse(match.group(1)!);
      if (build <= currentReleaseBuild) return null;
      String? downloadUrl;
      for (final asset in (json['assets'] as List? ?? const [])) {
        final map = Map<String, dynamic>.from(asset as Map);
        if ((map['name'] as String? ?? '').endsWith('.apk')) {
          downloadUrl = map['browser_download_url'] as String?;
          break;
        }
      }
      if (downloadUrl == null) return null;
      return (build: build, downloadUrl: downloadUrl, tag: tag);
    } catch (_) {
      lastCheckFailed = true;
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static Future<File> downloadApk(
    String url, {
    void Function(double progress)? onProgress,
  }) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.userAgentHeader, 'SmartAttendance2');
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('download failed: ${response.statusCode}');
      }
      final tempDir = await getTemporaryDirectory();
      final file = File(p.join(tempDir.path, 'SmartAttendance2-update.apk'));
      final sink = file.openWrite();
      var received = 0;
      final total = response.contentLength;
      await for (final chunk in response) {
        received += chunk.length;
        sink.add(chunk);
        if (total > 0) onProgress?.call(received / total);
      }
      await sink.close();
      return file;
    } finally {
      client.close(force: true);
    }
  }

  /// Opens Android's installer for the downloaded APK. Installing over
  /// the current app requires the same signing key (see class doc).
  static Future<bool> installApk(File file) async {
    try {
      final ok = await _mediaChannel.invokeMethod<bool>(
        'installApk',
        {'filePath': file.path},
      );
      return ok == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Checks once and, if a newer release exists and was not dismissed,
  /// shows a dialog with download & install. [manual] shows feedback
  /// even when already up to date (Settings button).
  static Future<void> checkAndPrompt(
    BuildContext context, {
    bool manual = false,
  }) async {
    final s = AppStrings.of(context);
    final update = await checkForUpdate();
    if (!context.mounted) return;
    if (update == null) {
      if (manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                lastCheckFailed ? s.updateCheckFailed : s.upToDate),
          ),
        );
      }
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!manual && prefs.getString('dismissed_update') == update.tag) {
      return;
    }
    if (!context.mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.system_update_rounded),
        title: Text(s.updateAvailable(update.build)),
        content: Text(s.updateHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(s.downloadAndInstall),
          ),
        ],
      ),
    );
    if (accepted != true) {
      await prefs.setString('dismissed_update', update.tag);
      return;
    }
    if (!context.mounted) return;
    var progress = 0.0;
    StateSetter? setDialogState;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          setDialogState = setState;
          return AlertDialog(
            title: Text(s.downloadingUpdate),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(
                    value: progress > 0 ? progress : null),
                const SizedBox(height: 10),
                Text('${(progress * 100).round()}%'),
              ],
            ),
          );
        },
      ),
    );
    try {
      final file = await downloadApk(
        update.downloadUrl,
        onProgress: (value) {
          progress = value;
          setDialogState?.call(() {});
        },
      );
      if (context.mounted) Navigator.pop(context);
      final started = await installApk(file);
      if (!started && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.updateInstallFailed)),
        );
      }
    } catch (_) {
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.updateInstallFailed)),
        );
      }
    }
  }
}
