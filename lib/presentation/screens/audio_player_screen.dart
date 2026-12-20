import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/models/audio_episode_model.dart';
import '../../data/models/book_model.dart';

class AudioPlayerScreen extends StatefulWidget {
  final BookModel book;

  const AudioPlayerScreen({super.key, required this.book});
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
  late AudioPlayer _player;
  bool _isPlaying = false;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  late final AudioPlayer _player;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<ProcessingState>? _processingSub;

  late int _currentIndex;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  bool _isPlaying = false;
  bool _isLoading = true;
  bool _autoAdvancing = false;
  double _speed = 1;

  AudioEpisode get _currentEpisode => widget.episodes[_currentIndex];

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      final source = widget.book.filePath.isNotEmpty
          ? AudioSource.file(
              widget.book.filePath,
              tag: MediaItem(
                id: widget.book.id.toString(),
                title: widget.book.title,
                artist: widget.book.author,
              ),
            )
          : AudioSource.uri(
              Uri.parse(widget.book.fileUrl),
              tag: MediaItem(
                id: widget.book.id.toString(),
                title: widget.book.title,
                artist: widget.book.author,
              ),
            );

      await _player.setAudioSource(source);

      _player.durationStream.listen((d) {
        if (mounted && d != null) setState(() => _duration = d);
      });

      _player.playerStateStream.listen((s) {
        if (mounted) setState(() => _isPlaying = s.playing);
      });

      _player.positionStream.listen((p) {
        if (mounted) setState(() => _position = p);
      });
    } catch (e) {
      debugPrint('Error: $e');
    }
  }

  @override
  void dispose() {
    _currentIndex = widget.initialIndex.clamp(0, widget.episodes.length - 1).toInt();
    _durationSub = _player.durationStream.listen((duration) {
      if (mounted) setState(() => _duration = duration ?? Duration.zero);
    });
    _positionSub = _player.positionStream.listen((position) {
      if (mounted) setState(() => _position = position);
    });
    _stateSub = _player.playerStateStream.listen((state) {
      if (mounted) setState(() => _isPlaying = state.playing);
    });
    _processingSub = _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed && !_autoAdvancing) {
        if (_currentIndex < widget.episodes.length - 1) {
          _autoAdvancing = true;
          _playEpisode(_currentIndex + 1).whenComplete(() => _autoAdvancing = false);
        } else {
          _player.pause();
        }
      }
    });
    _loadCurrentEpisode(autoPlay: true);
  }

  Future<void> _loadCurrentEpisode({bool autoPlay = false}) async {
    if (!mounted || widget.episodes.isEmpty) return;
    setState(() {
      _isLoading = true;
      _position = Duration.zero;
      _duration = Duration.zero;
    });
    try {
      final episode = _currentEpisode;
      if (episode.filePath.isEmpty) {
        throw StateError('این قسمت روی دستگاه دریافت نشده است.');
      }
      await _player.setAudioSource(
        AudioSource.file(
          episode.filePath,
          tag: MediaItem(
            id: episode.serverId.toString(),
            title: episode.title,
            album: widget.book.title,
            artist: widget.book.author,
          ),
        ),
      );
      if (autoPlay) unawaited(_player.play());
    } catch (e) {
      debugPrint('Audio player error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('پخش این قسمت ممکن نیست: $e', style: GoogleFonts.vazirmatn())),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _playEpisode(int index) async {
    if (index < 0 || index >= widget.episodes.length) return;
    setState(() => _currentIndex = index);
    await _loadCurrentEpisode(autoPlay: true);
  }

  Future<void> _togglePlay() async {
    if (_isPlaying) {
      await _player.pause();
    } else {
      if (_player.processingState == ProcessingState.idle) {
        await _loadCurrentEpisode(autoPlay: true);
      } else {
        unawaited(_player.play());
      }
    }
  }

  void _seekBy(int seconds) {
    final next = _position + Duration(seconds: seconds);
    final bounded = next < Duration.zero ? Duration.zero : next;
    final target = bounded > _duration ? _duration : bounded;
    _player.seek(target);
  }

  @override
  void dispose() {
    _durationSub?.cancel();
    _positionSub?.cancel();
    _stateSub?.cancel();
    _processingSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.book.title,
          style: GoogleFonts.vazirmatn(),
        ),
      ),
      body: Column(
        children: [
          const Spacer(),
          Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                colors: [
                  theme.colorScheme.primary,
                  theme.colorScheme.secondary,
                ],
              ),
            ),
            child: const Icon(
              Icons.headphones,
              size: 80,
              color: Colors.white,
            ),
          ).animate().scale(duration: 600.ms).fadeIn(),
          const SizedBox(height: 32),
          Text(
            widget.book.title,
            style: GoogleFonts.vazirmatn(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            widget.book.author,
            style: GoogleFonts.vazirmatn(fontSize: 14),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                Slider(
                  value: _position.inSeconds
                      .toDouble()
                      .clamp(0, _duration.inSeconds.toDouble()),
                  max: _duration.inSeconds.toDouble().clamp(1, 999999),
                  onChanged: (v) => _player.seek(Duration(seconds: v.toInt())),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(_fmt(_position)),
                    Text(_fmt(_duration)),
                  ],
                ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                iconSize: 40,
                icon: const Icon(Icons.replay_10),
                onPressed: () => _player.seek(
                  _position - const Duration(seconds: 10),
                ),
              ),
              const SizedBox(width: 16),
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.colorScheme.primary,
                ),
                child: IconButton(
                  iconSize: 48,
                  icon: Icon(
                    _isPlaying ? Icons.pause : Icons.play_arrow,
                    color: Colors.white,
                  ),
                  onPressed: () =>
                      _isPlaying ? _player.pause() : _player.play(),
                ),
              ),
              const SizedBox(width: 16),
              IconButton(
                iconSize: 40,
                icon: const Icon(Icons.forward_10),
                onPressed: () => _player.seek(
                  _position + const Duration(seconds: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 40),
        ],
    final cs = Theme.of(context).colorScheme;
    final episode = _currentEpisode;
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
            const SizedBox(height: 28),
            Column(children: [
              Slider(
                value: _position.inMilliseconds.toDouble().clamp(0.0, _duration.inMilliseconds > 0 ? _duration.inMilliseconds.toDouble() : 1.0).toDouble(),
                max: _duration.inMilliseconds > 0 ? _duration.inMilliseconds.toDouble() : 1,
                onChanged: _duration == Duration.zero ? null : (value) => _player.seek(Duration(milliseconds: value.round())),
              ),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(_format(_position), style: GoogleFonts.vazirmatn(fontSize: 11, color: cs.onSurfaceVariant)),
                Text(_format(_duration), style: GoogleFonts.vazirmatn(fontSize: 11, color: cs.onSurfaceVariant)),
              ]),
            ]),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _roundControl(
                icon: Icons.skip_previous_rounded,
                size: 34,
                onPressed: _currentIndex > 0 ? () => _playEpisode(_currentIndex - 1) : null,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 14),
              IconButton.filledTonal(
                tooltip: '۱۵ ثانیه عقب',
                iconSize: 30,
                onPressed: () => _seekBy(-10),
                icon: const Icon(Icons.replay_10_rounded),
              ),
              const SizedBox(width: 14),
              Container(
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [cs.primary, cs.tertiary]), boxShadow: [BoxShadow(color: cs.primary.withOpacity(.25), blurRadius: 16)]),
                child: IconButton(
                  iconSize: 42,
                  color: Colors.white,
                  onPressed: _isLoading ? null : _togglePlay,
                  icon: _isLoading
                      ? const SizedBox(width: 30, height: 30, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                      : Icon(_isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                ),
              ),
              const SizedBox(width: 14),
              IconButton.filledTonal(
                tooltip: '۱۵ ثانیه جلو',
                iconSize: 30,
                onPressed: () => _seekBy(10),
                icon: const Icon(Icons.forward_10_rounded),
              ),
              const SizedBox(width: 14),
              _roundControl(
                icon: Icons.skip_next_rounded,
                size: 34,
                onPressed: _currentIndex < widget.episodes.length - 1 ? () => _playEpisode(_currentIndex + 1) : null,
                color: cs.onSurfaceVariant,
              ),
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
                  _player.setSpeed(speed);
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
                  onTap: item.isDownloaded ? () => _playEpisode(index) : null,
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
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
