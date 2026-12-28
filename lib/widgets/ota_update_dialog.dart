import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme/app_theme.dart';
import '../services/native_bridge_service.dart';

class OtaUpdateDialog extends StatefulWidget {
  final String appTitle;
  final String versionName;
  final String releaseNotes;
  final String downloadUrl;
  final VoidCallback onLater;

  const OtaUpdateDialog({
    super.key,
    required this.appTitle,
    required this.versionName,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.onLater,
  });

  @override
  State<OtaUpdateDialog> createState() => _OtaUpdateDialogState();
}

class _OtaUpdateDialogState extends State<OtaUpdateDialog> {
  bool _downloading = false;
  int _percent = 0;
  String _statusText = '';
  String? _downloadedApkPath;
  String? _error;

  Future<void> _startDownloadAndInstall() async {
    final url = widget.downloadUrl.trim();
    if (url.isEmpty) {
      setState(() => _error = 'App update is temporarily unavailable. Please try again shortly.');
      return;
    }
    if (!url.toLowerCase().contains('.apk')) {
      final u = Uri.tryParse(url);
      if (u != null) {
        await launchUrl(u, mode: LaunchMode.externalApplication);
      }
      return;
    }

    setState(() {
      _downloading = true;
      _percent = 1;
      _statusText = 'Connecting...';
      _error = null;
    });

    try {
      final cacheDir = await NativeBridgeService.getApkCachePath();
      if (cacheDir.isEmpty) {
        throw Exception('Cache path unavailable');
      }
      final outPath = '$cacheDir/goturant_update.apk';
      final client = HttpClient();
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('HTTP ${res.statusCode}');
      }
      final total = res.contentLength;
      int received = 0;
      final outFile = File(outPath);
      final sink = outFile.openWrite();

      await for (final chunk in res) {
        sink.add(chunk);
        received += chunk.length;
        final pct = total > 0
            ? ((received * 100) / total).round().clamp(1, 99)
            : 50;
        final mb = (received / (1024 * 1024)).toStringAsFixed(1);
        final totMb = total > 0 ? (total / (1024 * 1024)).toStringAsFixed(1) : '?';
        if (mounted) {
          setState(() {
            _percent = pct;
            _statusText = '$mb MB / $totMb MB';
          });
        }
      }
      await sink.flush();
      await sink.close();
      client.close();

      if (!mounted) return;
      setState(() {
        _percent = 100;
        _downloadedApkPath = outPath;
        _statusText = 'Download complete! Opening Android installer...';
      });

      final installRes = await NativeBridgeService.installApk(outPath);
      if (installRes == 'permission_needed' && mounted) {
        setState(() {
          _downloading = false;
          _error = 'Please enable "Install Unknown Apps" for GoTurant, then tap Install Now.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _error = 'Download failed. Please check your internet connection and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          const Icon(Icons.system_update, color: AppTheme.primaryYellowDark),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Update Available v${widget.versionName}',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.releaseNotes.trim().isNotEmpty
                    ? widget.releaseNotes
                    : '${widget.appTitle} has a new update ready. Update right inside the app without losing any data.',
                style: const TextStyle(fontSize: 13),
              ),
              if (_downloading || _percent > 0) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _statusText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      flex: 0,
                      child: Text(
                        '$_percent%',
                        softWrap: false,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.ecoGreen,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: _percent / 100.0,
                    minHeight: 10,
                    backgroundColor: const Color(0xFFE5E7EB),
                    color: AppTheme.ecoGreen,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: AppTheme.dangerRed,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (!_downloading)
          TextButton(
            onPressed: widget.onLater,
            child: const Text('Later'),
          ),
        if (_downloadedApkPath != null)
          ElevatedButton(
            onPressed: () => NativeBridgeService.installApk(_downloadedApkPath!),
            child: const Text('Install Now'),
          )
        else
          ElevatedButton(
            onPressed: _downloading ? null : _startDownloadAndInstall,
            child: Text(_downloading ? 'Wait $_percent%' : 'Update'),
          ),
      ],
    );
  }
}
