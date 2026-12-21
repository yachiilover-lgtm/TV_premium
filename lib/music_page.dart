import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';

const _musicBlue = Color(0xFF168BFF);
const _musicPanel = Color(0xFF111D33);

class AudiusTrack {
  const AudiusTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.streamUrl,
    required this.artworkUrl,
    required this.durationSeconds,
    required this.permalink,
  });

  final String id;
  final String title;
  final String artist;
  final String streamUrl;
  final String? artworkUrl;
  final int durationSeconds;
  final String permalink;

  factory AudiusTrack.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map ? json['user'] as Map : const {};
    final artwork = json['artwork'] is Map ? json['artwork'] as Map : const {};
    final id = (json['id'] ?? '').toString();
    final title = (json['title'] ?? 'Untitled track').toString();
    final artist = (user['name'] ?? user['handle'] ?? 'Audius artist').toString();
    final duration = json['duration'];
    final streamable = json['is_streamable'] ?? json['isStreamable'];
    if (id.isEmpty || (streamable != true && streamable != 'true')) {
      throw const FormatException('Track is not publicly streamable');
    }
    return AudiusTrack(
      id: id,
      title: title,
      artist: artist,
      streamUrl: 'https://api.audius.co/v1/tracks/$id/stream?app_name=TVPREMIUM',
      artworkUrl: (artwork['_480x480'] ?? artwork['_1000x1000'] ?? artwork['_150x150'])?.toString(),
      durationSeconds: duration is num ? duration.toInt() : 0,
      permalink: (json['permalink'] ?? '').toString(),
    );
  }
}

class MusicPage extends StatefulWidget {
  const MusicPage({super.key, required this.query, required this.mobile});
  final String query;
  final bool mobile;

  @override
  State<MusicPage> createState() => _MusicPageState();
}

class _MusicPageState extends State<MusicPage> {
  final AudioPlayer _player = AudioPlayer();
  final http.Client _client = http.Client();
  final List<AudiusTrack> _tracks = [];
  Timer? _searchDebounce;
  String? _error;
  bool _loading = false;
  int _request = 0;
  int _currentIndex = -1;
  AudiusTrack? _current;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MusicPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      _searchDebounce?.cancel();
      _searchDebounce = Timer(const Duration(milliseconds: 450), _load);
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _client.close();
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    final query = widget.query.trim();
    setState(() { _loading = true; _error = null; _tracks.clear(); });
    try {
      final path = query.isEmpty ? '/tracks/trending' : '/tracks/search';
      final uri = Uri.https('api.audius.co', '/v1$path', {
        'app_name': 'TVPREMIUM',
        'limit': '30',
        if (query.isNotEmpty) 'query': query,
      });
      final response = await _client.get(uri).timeout(const Duration(seconds: 25));
      if (response.statusCode != 200) {
        throw Exception('Audius API returned HTTP ${response.statusCode}');
      }
      final payload = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final rows = payload['data'];
      if (rows is! List) throw const FormatException('Unexpected Audius response');
      final found = <AudiusTrack>[];
      for (final row in rows.whereType<Map<String, dynamic>>()) {
        try { found.add(AudiusTrack.fromJson(row)); } catch (_) {}
      }
      if (!mounted || request != _request) return;
      setState(() { _tracks.addAll(found); _loading = false; });
      if (found.isEmpty) setState(() => _error = 'No publicly streamable tracks found. Try another search.');
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = 'Music catalogue could not load. Check internet and retry.';
      });
    }
  }

  Future<void> _playAt(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    final track = _tracks[index];
    setState(() { _currentIndex = index; _current = track; _error = null; });
    try {
      await _player.setUrl(track.streamUrl);
      await _player.play();
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not play this track. Try another one.');
    }
  }

  Future<void> _next() async {
    if (_currentIndex + 1 < _tracks.length) await _playAt(_currentIndex + 1);
  }

  Future<void> _previous() async {
    if (_currentIndex > 0) {
      await _playAt(_currentIndex - 1);
    } else if (_current != null) {
      await _player.seek(Duration.zero);
    }
  }

  String _time(Duration? value) {
    if (value == null) return '0:00';
    final minutes = value.inMinutes;
    final seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Widget _artwork(String? url, {double size = 52}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: SizedBox(
        width: size, height: size,
        child: url == null || url.isEmpty
            ? Container(color: _musicPanel, child: const Icon(Icons.music_note, color: _musicBlue))
            : Image.network(url, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(color: _musicPanel, child: const Icon(Icons.music_note, color: _musicBlue))),
      ),
    );
  }

  Widget _playerBar() {
    final track = _current;
    if (track == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: _musicPanel, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)),
      child: Column(children: [
        Row(children: [
          _artwork(track.artworkUrl, size: 48),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(track.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12)),
          ])),
          StreamBuilder<PlayerState>(
            stream: _player.playerStateStream,
            builder: (_, snap) {
              final state = snap.data;
              final playing = state?.playing ?? false;
              final completed = state?.processingState == ProcessingState.completed;
              return IconButton(
                tooltip: playing ? 'Pause' : 'Play',
                onPressed: () {
                  if (completed) { _player.seek(Duration.zero); _player.play(); }
                  else if (playing) { _player.pause(); }
                  else { _player.play(); }
                },
                icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_fill, color: _musicBlue, size: 38),
              );
            },
          ),
          IconButton(onPressed: _previous, icon: const Icon(Icons.skip_previous)),
          IconButton(onPressed: _next, icon: const Icon(Icons.skip_next)),
        ]),
        StreamBuilder<Duration?>(
          stream: _player.durationStream,
          builder: (_, durationSnap) => StreamBuilder<Duration>(
            stream: _player.positionStream,
            builder: (_, positionSnap) {
              final duration = durationSnap.data ?? Duration.zero;
              final position = positionSnap.data ?? Duration.zero;
              final max = duration.inMilliseconds.toDouble();
              final value = position.inMilliseconds.toDouble().clamp(0.0, max > 0 ? max : 1.0).toDouble();
              return Row(children: [
                Text(_time(position), style: const TextStyle(fontSize: 10, color: Colors.white54)),
                Expanded(child: Slider(
                  value: value,
                  max: max > 0 ? max : 1,
                  onChanged: duration == Duration.zero ? null : (v) => _player.seek(Duration(milliseconds: v.toInt())),
                )),
                Text(_time(durationSnap.data), style: const TextStyle(fontSize: 10, color: Colors.white54)),
              ]);
            },
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(widget.mobile ? 14 : 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.graphic_eq, color: _musicBlue, size: 28),
          const SizedBox(width: 10),
          const Expanded(child: Text('MUSIC', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold))),
          IconButton(tooltip: 'Refresh music', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
        ]),
        const SizedBox(height: 4),
        Text(widget.query.trim().isEmpty ? 'Discover independent music on Audius' : 'Search results for “${widget.query.trim()}”',
          style: const TextStyle(color: Colors.white60)),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent))),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ]),
        ),
        const SizedBox(height: 10),
        Expanded(child: _tracks.isEmpty
            ? Center(child: Text(_loading ? 'Loading tracks…' : 'No tracks to show.', style: const TextStyle(color: Colors.white54)))
            : ListView.separated(
                itemCount: _tracks.length,
                separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white10),
                itemBuilder: (_, index) {
                  final track = _tracks[index];
                  final active = _current?.id == track.id;
                  return ListTile(
                    autofocus: index == 0 && !widget.mobile,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    leading: _artwork(track.artworkUrl),
                    title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w600, color: active ? _musicBlue : Colors.white)),
                    subtitle: Text(track.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (track.durationSeconds > 0) Text(_time(Duration(seconds: track.durationSeconds)), style: const TextStyle(color: Colors.white38, fontSize: 11)),
                      IconButton(tooltip: 'Play track', onPressed: () => _playAt(index),
                        icon: Icon(active ? Icons.equalizer : Icons.play_circle_outline, color: _musicBlue)),
                    ]),
                    onTap: () => _playAt(index),
                  );
                },
              )),
        if (_current != null) ...[
          const SizedBox(height: 10),
          _playerBar(),
        ],
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Music provided by Audius. Track availability and rights are set by each creator. Streaming requires an internet connection.',
            style: TextStyle(color: Colors.white38, fontSize: 10)),
        ),
      ]),
    );
  }
}
