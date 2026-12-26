import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/models/audio_episode_model.dart';
import '../../data/models/book_model.dart';
import '../../services/api_service.dart';
import '../../core/services/download_service.dart';

class AudioPlayerScreen extends StatefulWidget {
  final BookModel book;
  final List<AudioEpisode> episodes;
  final int initialIndex;

  const AudioPlayerScreen({
    super.key,
    required this.book,
    required this.episodes,
    this.initialIndex = 0,
  }) : assert(episodes.length > 0);

  @override
  State<AudioPlayerScreen> createState() => _AudioPlayerScreenState();
}

class _AudioPlayerScreenState extends State<AudioPlayerScreen> {
  late final AudioPlayer _player;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<ProcessingState>? _processingSub;
  StreamSubscription<PlaybackEvent>? _errorSub;
  Timer? _listenFlushTimer;
  DateTime? _playSegmentStartedAt;
  int _pendingListenSeconds = 0;
  bool _flushingListenTime = false;

  late int _currentIndex;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  bool _isPlaying = false;
  bool _isLoading = true;
  bool _autoAdvancing = false;
  bool _closing = false;
  double _speed = 1;
  String? _playbackError;

  AudioEpisode get _currentEpisode => widget.episodes[_currentIndex];

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    _currentIndex = widget.initialIndex.clamp(0, widget.episodes.length - 1).toInt();

    _durationSub = _player.durationStream.listen((duration) {
      if (mounted) setState(() => _duration = duration ?? Duration.zero);
    });
    _positionSub = _player.positionStream.listen((position) {
      if (mounted) setState(() => _position = position);
    });
    _stateSub = _player.playerStateStream.listen((state) {
      if (mounted) setState(() => _isPlaying = state.playing);
      _updateListeningClock(state.playing);
    });
    _processingSub = _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed && !_autoAdvancing && !_closing) {
        if (_currentIndex < widget.episodes.length - 1) {
          unawaited(_advanceToNextEpisode());
        } else if (mounted) {
          setState(() => _isPlaying = false);
        }
      }
    });
    // just_audio 0.9.x reports playback failures through playbackEventStream.onError.
    // errorStream was introduced in just_audio 0.10.0, so using it here breaks
    // builds that resolve the project's current 0.9.46 dependency.
    _errorSub = _player.playbackEventStream.listen(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        if (error is PlayerException) {
          _handlePlayerError(error);
          return;
        }
        _handleUnknownPlayerError(error, stackTrace);
      },
    );
    unawaited(_configureAndLoad());
  }

  void _updateListeningClock(bool playing) {
    if (playing) {
      _playSegmentStartedAt ??= DateTime.now();
      _listenFlushTimer ??= Timer.periodic(const Duration(seconds: 30), (_) {
        _collectListeningSeconds();
        unawaited(_flushListeningTime());
      });
    } else {
      _collectListeningSeconds();
      _listenFlushTimer?.cancel();
      _listenFlushTimer = null;
      unawaited(_flushListeningTime());
    }
  }

  void _collectListeningSeconds() {
    final startedAt = _playSegmentStartedAt;
    if (startedAt == null) return;
    final elapsed = DateTime.now().difference(startedAt).inSeconds;
    if (elapsed > 0) {
      _pendingListenSeconds += elapsed;
      _playSegmentStartedAt = DateTime.now();
    }
  }

  Future<void> _flushListeningTime() async {
    if (_flushingListenTime || _pendingListenSeconds <= 0) return;
    _flushingListenTime = true;
    final seconds = _pendingListenSeconds;
    _pendingListenSeconds = 0;
    try {
      final user = await ApiService.getCurrentUser();
      final serverBookId = widget.book.serverId ?? _currentEpisode.bookServerId;
      if (user?.id != null && serverBookId > 0) {
        await ApiService.recordActivity(
          userId: user!.id!,
          bookId: serverBookId,
          localBookId: widget.book.id,
          action: 'listen',
          seconds: seconds,
        );
      }
    } catch (error) {
      // Do not fail playback if reading statistics cannot be synchronized.
      debugPrint('Could not record listening time: $error');
      _pendingListenSeconds += seconds;
    } finally {
      _flushingListenTime = false;
      if (_pendingListenSeconds > 0 && !_isPlaying) {
        unawaited(_flushListeningTime());
      }
    }
  }

  Future<void> _configureAndLoad() async {
    try {
      final audioSession = await AudioSession.instance;
      await audioSession.configure(AudioSessionConfiguration.music());
    } catch (error) {
      // Audio focus configuration is platform-dependent; local playback may still work.
      debugPrint('Audio session configuration warning: $error');
    }
    await _loadCurrentEpisode(autoPlay: true);
  }

  void _handlePlayerError(PlayerException error) {
    debugPrint('Audio playback error ${error.code}: ${error.message}');
    if (!mounted || _closing) return;
    final message = error.message?.trim().isNotEmpty == true
        ? error.message!
        : 'فایل صوتی قابل پخش نیست.';
    setState(() {
      _playbackError = message;
      _isPlaying = false;
      _isLoading = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('خطای پخش: $message', style: GoogleFonts.vazirmatn())),
    );
  }

  void _handleUnknownPlayerError(Object error, StackTrace stackTrace) {
    debugPrint('Unexpected audio stream error: $error\n$stackTrace');
    if (!mounted || _closing) return;
    final message = error.toString().trim().isEmpty
        ? 'خطای پیش‌بینی‌نشده‌ای هنگام پخش رخ داد.'
        : error.toString();
    setState(() {
      _playbackError = message;
      _isPlaying = false;
      _isLoading = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('خطای پخش: $message', style: GoogleFonts.vazirmatn())),
    );
  }

  Future<void> _loadCurrentEpisode({bool autoPlay = false}) async {
    if (!mounted || widget.episodes.isEmpty || _closing) return;
    setState(() {
      _isLoading = true;
      _playbackError = null;
      _position = Duration.zero;
      _duration = Duration.zero;
      _isPlaying = false;
    });

    try {
      final episode = _currentEpisode;
      final localPath = episode.filePath.trim();
      if (localPath.isEmpty) {
        throw StateError('این قسمت هنوز روی دستگاه دریافت نشده است. ابتدا آن را دانلود کنید.');
      }
      final localFile = File(localPath);
      if (!await localFile.exists()) {
        throw StateError('فایل دانلودشده پیدا نشد؛ این قسمت را دوباره دانلود کنید.');
      }
      if (await localFile.length() <= 0) {
        throw StateError('فایل صوتی خالی است؛ آن را حذف و دوباره دانلود کنید.');
      }
      if (!await DownloadService().isValidAudioFile(
        localPath,
        episode.fileExtension,
      )) {
        throw StateError('فایل صوتی ناقص یا خراب است؛ آن را دوباره دانلود کنید.');
      }

      await _player.stop();
      await _player.setAudioSource(
        AudioSource.file(
          localPath,
          tag: MediaItem(
            id: 'episode-${episode.serverId}',
            title: episode.title,
            album: widget.book.title,
            artist: widget.book.author.isEmpty ? 'کتابخانه شهید بهشتی' : widget.book.author,
          ),
        ),
        initialPosition: Duration.zero,
        preload: true,
      );
      await _player.setSpeed(_speed);
      if (autoPlay) unawaited(_playSafely());
    } on PlayerException catch (error) {
      _handlePlayerError(error);
    } catch (error, stackTrace) {
      debugPrint('Unable to prepare audio episode: $error\n$stackTrace');
      if (mounted) {
        setState(() {
          _playbackError = error.toString();
          _isPlaying = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('آماده‌سازی پخش انجام نشد: $error', style: GoogleFonts.vazirmatn())),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _playSafely() async {
    try {
      await _player.play();
    } on PlayerException catch (error) {
      _handlePlayerError(error);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _playbackError = error.toString();
        _isPlaying = false;
      });
      debugPrint('Audio play command failed: $error');
    }
  }

  Future<void> _advanceToNextEpisode() async {
    if (_autoAdvancing || _currentIndex >= widget.episodes.length - 1) return;
    _autoAdvancing = true;
    try {
      await _playEpisode(_currentIndex + 1);
    } finally {
      _autoAdvancing = false;
    }
  }

  Future<void> _playEpisode(int index) async {
    if (index < 0 || index >= widget.episodes.length || _closing) return;
    if (mounted) setState(() => _currentIndex = index);
    await _loadCurrentEpisode(autoPlay: true);
  }

  Future<void> _togglePlay() async {
    if (_isLoading || _closing) return;
    try {
      if (_isPlaying) {
        await _player.pause();
        return;
      }
      if (_player.processingState == ProcessingState.idle ||
          _player.processingState == ProcessingState.completed ||
          _playbackError != null) {
        await _loadCurrentEpisode(autoPlay: true);
      } else {
        unawaited(_playSafely());
      }
    } catch (error) {
      debugPrint('Audio toggle failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تغییر وضعیت پخش انجام نشد: $error', style: GoogleFonts.vazirmatn())),
        );
      }
    }
  }

  void _seekBy(int seconds) {
    if (_duration <= Duration.zero || _isLoading) return;
    final next = _position + Duration(seconds: seconds);
    final bounded = next < Duration.zero ? Duration.zero : next;
    final target = bounded > _duration ? _duration : bounded;
    unawaited(_player.seek(target).catchError((error) {
      debugPrint('Audio seek failed: $error');
    }));
  }

  @override
  void dispose() {
    _collectListeningSeconds();
    _listenFlushTimer?.cancel();
    _listenFlushTimer = null;
    _closing = true;
    unawaited(_flushListeningTime());
    _durationSub?.cancel();
    _positionSub?.cancel();
    _stateSub?.cancel();
    _processingSub?.cancel();
    _errorSub?.cancel();
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final episode = _currentEpisode;
    final sliderMax = _duration.inMilliseconds > 0 ? _duration.inMilliseconds.toDouble() : 1.0;
    final sliderValue = _position.inMilliseconds.toDouble().clamp(0.0, sliderMax).toDouble();
    return Scaffold(
      appBar: AppBar(
        title: Text('پخش کتاب صوتی', style: GoogleFonts.vazirmatn(fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 30),
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 22),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30),
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [cs.primary, cs.secondary, cs.tertiary],
                ),
                boxShadow: [BoxShadow(color: cs.primary.withOpacity(.22), blurRadius: 25, offset: const Offset(0, 13))],
              ),
              child: Column(children: [
                Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(.16),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: Colors.white.withOpacity(.22)),
                  ),
                  child: const Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 100),
                ),
                const SizedBox(height: 22),
                Text(widget.book.title, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                  style: GoogleFonts.vazirmatn(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 7),
                Text(widget.book.author, style: GoogleFonts.vazirmatn(color: Colors.white.withOpacity(.82), fontSize: 12)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white.withOpacity(.15), borderRadius: BorderRadius.circular(30)),
                  child: Text('قسمت ${episode.episodeNumber} • ${episode.title}', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.vazirmatn(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ]),
            ),
            const SizedBox(height: 20),
            if (_playbackError != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: cs.errorContainer, borderRadius: BorderRadius.circular(12)),
                child: Text('پخش این قسمت با مشکل روبه‌رو شد. از دکمه پخش برای تلاش دوباره استفاده کنید.\n$_playbackError',
                    style: GoogleFonts.vazirmatn(fontSize: 11, color: cs.onErrorContainer)),
              ),
            Column(children: [
              Slider(
                value: sliderValue,
                max: sliderMax,
                onChanged: _duration == Duration.zero || _isLoading
                    ? null
                    : (value) => _player.seek(Duration(milliseconds: value.round())),
              ),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(_format(_position), style: GoogleFonts.vazirmatn(fontSize: 11, color: cs.onSurfaceVariant)),
                Text(_format(_duration), style: GoogleFonts.vazirmatn(fontSize: 11, color: cs.onSurfaceVariant)),
              ]),
            ]),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _roundControl(icon: Icons.skip_previous_rounded, size: 34,
                onPressed: _currentIndex > 0 && !_isLoading ? () => _playEpisode(_currentIndex - 1) : null, color: cs.onSurfaceVariant),
              const SizedBox(width: 8),
              IconButton.filledTonal(tooltip: '۱۰ ثانیه عقب', iconSize: 30,
                onPressed: _isLoading ? null : () => _seekBy(-10), icon: const Icon(Icons.replay_10_rounded)),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [cs.primary, cs.tertiary]), boxShadow: [BoxShadow(color: cs.primary.withOpacity(.25), blurRadius: 16)]),
                child: IconButton(
                  iconSize: 42, color: Colors.white,
                  onPressed: _isLoading ? null : _togglePlay,
                  icon: _isLoading
                      ? const SizedBox(width: 30, height: 30, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                      : Icon(_isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(tooltip: '۱۰ ثانیه جلو', iconSize: 30,
                onPressed: _isLoading ? null : () => _seekBy(10), icon: const Icon(Icons.forward_10_rounded)),
              const SizedBox(width: 8),
              _roundControl(icon: Icons.skip_next_rounded, size: 34,
                onPressed: _currentIndex < widget.episodes.length - 1 && !_isLoading ? () => _playEpisode(_currentIndex + 1) : null, color: cs.onSurfaceVariant),
            ]),
            const SizedBox(height: 18),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('سرعت پخش', style: GoogleFonts.vazirmatn(fontSize: 11, color: cs.onSurfaceVariant)),
              const SizedBox(width: 10),
              DropdownButton<double>(
                value: _speed,
                underline: const SizedBox.shrink(),
                items: const [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]
                    .map((speed) => DropdownMenuItem(value: speed, child: Text('${speed}x', style: GoogleFonts.vazirmatn(fontSize: 12))))
                    .toList(),
                onChanged: (speed) {
                  if (speed == null) return;
                  setState(() => _speed = speed);
                  unawaited(_player.setSpeed(speed).catchError((error) {
                    debugPrint('Could not change playback speed: $error');
                  }));
                },
              ),
            ]),
            const SizedBox(height: 28),
            Text('قسمت‌های دیگر', style: GoogleFonts.vazirmatn(fontWeight: FontWeight.w900, fontSize: 14, color: cs.onSurface)),
            const SizedBox(height: 10),
            ...List.generate(widget.episodes.length, (index) {
              final item = widget.episodes[index];
              final active = index == _currentIndex;
              return Container(
                margin: const EdgeInsets.only(bottom: 7),
                decoration: BoxDecoration(
                  color: active ? cs.primary.withOpacity(.09) : cs.surfaceVariant.withOpacity(.45),
                  borderRadius: BorderRadius.circular(14),
                  border: active ? Border.all(color: cs.primary.withOpacity(.35)) : null,
                ),
                child: ListTile(
                  dense: true,
                  leading: CircleAvatar(radius: 17, backgroundColor: active ? cs.primary : cs.surfaceVariant,
                    child: Text('${item.episodeNumber}', style: GoogleFonts.vazirmatn(color: active ? Colors.white : cs.onSurface, fontSize: 11, fontWeight: FontWeight.bold))),
                  title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.vazirmatn(fontSize: 11, fontWeight: active ? FontWeight.w900 : FontWeight.w600)),
                  trailing: Icon(active ? Icons.graphic_eq_rounded : Icons.play_arrow_rounded, color: cs.primary),
                  onTap: item.isDownloaded && !_isLoading ? () => _playEpisode(index) : null,
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _roundControl({required IconData icon, required double size, required VoidCallback? onPressed, required Color color}) {
    return IconButton(iconSize: size, onPressed: onPressed, color: color, disabledColor: color.withOpacity(.25), icon: Icon(icon));
  }

  String _format(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}
