import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/services/download_service.dart';
import '../../core/database/db_helper.dart';
import '../../data/models/audio_episode_model.dart';
import '../../data/models/book_model.dart';
import '../../services/api_service.dart';
import '../widgets/book_cover.dart';
import 'audio_player_screen.dart';

class AudioBookScreen extends StatefulWidget {
  final BookModel book;

  const AudioBookScreen({super.key, required this.book});

  @override
  State<AudioBookScreen> createState() => _AudioBookScreenState();
}

class _AudioBookScreenState extends State<AudioBookScreen> {
  List<AudioEpisode> _episodes = [];
  bool _loading = true;
  bool _downloadingAll = false;
  double _downloadProgress = 0;
  int _completedDownloads = 0;

  int get _bookServerId => widget.book.serverId ?? 0;
  int get _downloadedCount => _episodes.where((e) => e.isDownloaded).length;
  bool get _allDownloaded =>
      _episodes.isNotEmpty && _downloadedCount == _episodes.length;

  @override
  void initState() {
    super.initState();
    _loadEpisodes();
  }

  Future<void> _loadEpisodes() async {
    setState(() => _loading = true);
    if (_bookServerId <= 0) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    final episodes = await ApiService.fetchAudioEpisodes(_bookServerId);
    final verified = <AudioEpisode>[];
    for (final episode in episodes) {
      var localPath = episode.filePath;
      if (localPath.isNotEmpty &&
          !await DownloadService().isValidAudioFile(
            localPath,
            episode.fileExtension,
          )) {
        localPath = '';
        await DBHelper.updateAudioEpisodeDownload(episode.serverId, '');
      }
      verified.add(episode.copyWith(filePath: localPath));
    }
    if (!mounted) return;
    setState(() {
      _episodes = verified;
      _loading = false;
    });
    await _syncParentDownloadStatus();
  }

  Future<void> _syncParentDownloadStatus() async {
    final localBookId = widget.book.id;
    if (localBookId == null) return;
    final complete = _episodes.isNotEmpty &&
        _episodes.every((episode) => episode.isDownloaded);
    final totalSize = complete
        ? _episodes.fold<int>(0, (sum, episode) => sum + episode.fileSize)
        : 0;
    await DBHelper.setAudioBookDownloaded(
      localBookId,
      complete,
      totalFileSize: totalSize,
    );
  }

  Future<void> _downloadAll() async {
    if (_downloadingAll || _episodes.isEmpty) return;
    setState(() {
      _downloadingAll = true;
      _downloadProgress = 0;
      _completedDownloads = 0;
    });

    var failed = 0;
    for (var i = 0; i < _episodes.length; i++) {
      final episode = _episodes[i];
      if (episode.isDownloaded &&
          await DownloadService().isValidAudioFile(
            episode.filePath,
            episode.fileExtension,
          )) {
        _completedDownloads++;
        continue;
      }

      final path = await DownloadService().downloadAudioEpisode(
        episode: episode,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _downloadProgress =
                ((_completedDownloads + progress) / _episodes.length)
                    .clamp(0.0, 1.0).toDouble();
          });
        },
      );
      if (path == null) {
        failed++;
      } else {
        _episodes[i] = episode.copyWith(filePath: path);
      }
      _completedDownloads++;
      if (mounted) {
        setState(() {
          _downloadProgress =
              (_completedDownloads / _episodes.length).clamp(0.0, 1.0).toDouble();
        });
      }
    }

    if (!mounted) return;
    setState(() => _downloadingAll = false);
    await _syncParentDownloadStatus();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          failed == 0
              ? 'همه قسمت‌های کتاب با موفقیت دریافت شدند.'
              : '$failed قسمت دریافت نشد؛ می‌توانید دوباره تلاش کنید.',
          style: GoogleFonts.vazirmatn(),
        ),
        backgroundColor: failed == 0 ? Colors.green.shade700 : Colors.orange.shade800,
      ),
    );
  }

  Future<void> _downloadOne(int index) async {
    final episode = _episodes[index];
    final path = await DownloadService().downloadAudioEpisode(
      episode: episode,
      onProgress: (_) {
        if (mounted) setState(() {});
      },
    );
    if (!mounted) return;
    if (path == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('دریافت این قسمت ناموفق بود.', style: GoogleFonts.vazirmatn()),
        ),
      );
      return;
    }
    setState(() => _episodes[index] = episode.copyWith(filePath: path));
    await _syncParentDownloadStatus();
  }

  Future<void> _deleteDownloads() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('حذف فایل‌های صوتی', style: GoogleFonts.vazirmatn(fontWeight: FontWeight.bold)),
        content: Text('تمام قسمت‌های دانلودشده این کتاب از دستگاه حذف شوند؟', style: GoogleFonts.vazirmatn()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('انصراف', style: GoogleFonts.vazirmatn())),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text('حذف', style: GoogleFonts.vazirmatn())),
        ],
      ),
    );
    if (confirmed != true || _bookServerId <= 0) return;
    final ok = await DownloadService().deleteAudioBookDownloads(bookServerId: _bookServerId);
    if (widget.book.id != null) {
      await DBHelper.setAudioBookDownloaded(widget.book.id!, false);
    }
    if (!mounted) return;
    await _loadEpisodes();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'فایل‌ها از حافظه حذف شدند.' : 'حذف فایل‌ها انجام نشد.', style: GoogleFonts.vazirmatn())),
    );
  }

  Future<void> _playEpisode(int index) async {
    if (index < 0 || index >= _episodes.length) return;
    final episode = _episodes[index];
    final valid = episode.isDownloaded &&
        await DownloadService().isValidAudioFile(
          episode.filePath,
          episode.fileExtension,
        );
    if (!mounted) return;
    if (!valid) {
      setState(() => _episodes[index] = episode.copyWith(filePath: ''));
      await DBHelper.updateAudioEpisodeDownload(episode.serverId, '');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فایل این قسمت خراب یا ناقص است؛ آن را دوباره دریافت کنید.', style: GoogleFonts.vazirmatn())),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AudioPlayerScreen(
          book: widget.book,
          episodes: _episodes,
          initialIndex: index,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: Text('کتاب صوتی', style: GoogleFonts.vazirmatn(fontWeight: FontWeight.bold)),
        actions: [
          if (_downloadedCount > 0)
            IconButton(
              tooltip: 'حذف فایل‌های دانلودشده',
              onPressed: _deleteDownloads,
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadEpisodes,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
                children: [
                  _buildHero(theme),
                  const SizedBox(height: 18),
                  _buildDownloadPanel(theme),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'فهرست قسمت‌ها',
                          style: GoogleFonts.vazirmatn(fontSize: 17, fontWeight: FontWeight.w900, color: cs.onSurface),
                        ),
                      ),
                      Text(
                        '${_episodes.length} قسمت',
                        style: GoogleFonts.vazirmatn(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_episodes.isEmpty)
                    _buildEmptyState(theme)
                  else
                    ...List.generate(_episodes.length, (index) => _buildEpisodeTile(theme, index)),
                ],
              ),
            ),
    );
  }

  Widget _buildHero(ThemeData theme) {
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [cs.primary, cs.secondary, cs.tertiary],
        ),
        boxShadow: [
          BoxShadow(color: cs.primary.withOpacity(.22), blurRadius: 24, offset: const Offset(0, 12)),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(color: Colors.white.withOpacity(.16), borderRadius: BorderRadius.circular(18)),
                child: BookCover(book: widget.book, width: 96, height: 128, radius: 14, baseUrl: ApiService.fileBaseUrl),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.book.title, maxLines: 3, overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.vazirmatn(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    Text(widget.book.author.isEmpty ? 'نویسنده نامشخص' : widget.book.author,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.vazirmatn(color: Colors.white.withOpacity(.86), fontSize: 12)),
                    const SizedBox(height: 14),
                    Row(children: [
                      const Icon(Icons.headphones_rounded, color: Colors.white, size: 17),
                      const SizedBox(width: 6),
                      Text('نسخه صوتی چندقسمتی', style: GoogleFonts.vazirmatn(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                    ]),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _heroStat(Icons.library_music_rounded, '${_episodes.length}', 'قسمت'),
              const SizedBox(width: 10),
              _heroStat(Icons.download_done_rounded, '$_downloadedCount', 'دریافت‌شده'),
              const SizedBox(width: 10),
              _heroStat(Icons.cloud_done_rounded, _allDownloaded ? 'آماده' : 'آنلاین', 'وضعیت'),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(duration: 450.ms).slideY(begin: .06, end: 0);
  }

  Widget _heroStat(IconData icon, String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(color: Colors.white.withOpacity(.14), borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          Icon(icon, size: 17, color: Colors.white),
          const SizedBox(height: 4),
          Text(value, style: GoogleFonts.vazirmatn(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900)),
          Text(label, style: GoogleFonts.vazirmatn(color: Colors.white.withOpacity(.8), fontSize: 9)),
        ]),
      ),
    );
  }

  Widget _buildDownloadPanel(ThemeData theme) {
    final cs = theme.colorScheme;
    final complete = _allDownloaded;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surfaceVariant.withOpacity(.55),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant.withOpacity(.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(complete ? Icons.verified_rounded : Icons.download_for_offline_rounded, color: complete ? Colors.green : cs.primary, size: 25),
            const SizedBox(width: 9),
            Expanded(child: Text(complete ? 'همه قسمت‌ها آماده پخش هستند' : 'دریافت کامل کتاب', style: GoogleFonts.vazirmatn(fontSize: 14, fontWeight: FontWeight.w900, color: cs.onSurface))),
          ]),
          const SizedBox(height: 7),
          Text(
            complete
                ? 'می‌توانید هر قسمت را جداگانه انتخاب کنید و بدون اینترنت گوش دهید.'
                : 'با دریافت کامل کتاب، تمام قسمت‌ها برای گوش‌دادن آفلاین ذخیره می‌شوند.',
            style: GoogleFonts.vazirmatn(fontSize: 11, color: cs.onSurfaceVariant),
          ),
          if (_downloadingAll) ...[
            const SizedBox(height: 14),
            LinearProgressIndicator(value: _downloadProgress, minHeight: 7, borderRadius: BorderRadius.circular(10)),
            const SizedBox(height: 7),
            Text('${(_downloadProgress * 100).round()}٪  •  $_completedDownloads از ${_episodes.length} قسمت',
              textAlign: TextAlign.center, style: GoogleFonts.vazirmatn(fontSize: 10, color: cs.onSurfaceVariant)),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _episodes.isEmpty || _downloadingAll || complete ? null : _downloadAll,
            icon: _downloadingAll
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Icon(complete ? Icons.check_rounded : Icons.download_rounded),
            label: Text(_downloadingAll ? 'در حال دریافت قسمت‌ها...' : complete ? 'دریافت کامل شد' : 'دریافت کتاب (${_episodes.length} قسمت)',
              style: GoogleFonts.vazirmatn(fontWeight: FontWeight.bold)),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
          ),
        ],
      ),
    );
  }

  Widget _buildEpisodeTile(ThemeData theme, int index) {
    final episode = _episodes[index];
    final cs = theme.colorScheme;
    final downloaded = episode.isDownloaded;
    final downloading = DownloadService().isEpisodeDownloading(episode.serverId);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: downloaded ? Colors.green.withOpacity(.28) : cs.outlineVariant.withOpacity(.45)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(.035), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: downloaded ? () => _playEpisode(index) : () => _downloadOne(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
          child: Row(children: [
            Container(
              width: 45, height: 45,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: LinearGradient(colors: downloaded ? [Colors.green.shade500, Colors.teal.shade600] : [cs.primary, cs.tertiary]),
              ),
              child: Center(child: Text('${episode.episodeNumber.toString().padLeft(2, '0')}', style: GoogleFonts.vazirmatn(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14))),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(episode.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.vazirmatn(fontSize: 12, fontWeight: FontWeight.w900, color: cs.onSurface)),
              const SizedBox(height: 4),
              Text('${episode.readableDuration}  •  ${episode.readableSize}', style: GoogleFonts.vazirmatn(fontSize: 10, color: cs.onSurfaceVariant)),
              if (episode.description.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(episode.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.vazirmatn(fontSize: 9, color: cs.onSurfaceVariant)),
              ],
            ])),
            const SizedBox(width: 8),
            if (downloading)
              SizedBox(width: 24, height: 24, child: CircularProgressIndicator(value: DownloadService().episodeProgress(episode.serverId) > 0 ? DownloadService().episodeProgress(episode.serverId) : null, strokeWidth: 2.5))
            else
              Icon(downloaded ? Icons.play_circle_fill_rounded : Icons.download_rounded, color: downloaded ? Colors.green : cs.primary, size: 28),
          ]),
        ),
      ),
    ).animate().fadeIn(delay: (index * 35).ms).slideX(begin: .04, end: 0);
  }

  Widget _buildEmptyState(ThemeData theme) {
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(color: cs.surfaceVariant.withOpacity(.45), borderRadius: BorderRadius.circular(22)),
      child: Column(children: [
        Icon(Icons.library_music_outlined, size: 52, color: cs.primary.withOpacity(.55)),
        const SizedBox(height: 12),
        Text('هنوز قسمتی برای این کتاب ثبت نشده است', textAlign: TextAlign.center, style: GoogleFonts.vazirmatn(fontWeight: FontWeight.bold, color: cs.onSurface)),
        const SizedBox(height: 6),
        Text('پس از افزودن قسمت‌ها در پنل مدیریت، فهرست آن‌ها اینجا نمایش داده می‌شود.', textAlign: TextAlign.center, style: GoogleFonts.vazirmatn(fontSize: 11, color: cs.onSurfaceVariant)),
      ]),
    );
  }
}
