import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'services/epg_service.dart';

void main() {
  runApp(const TVPremium());
}

const bg = Color(0xFF080F20);
const panel = Color(0xFF111D33);
const blue = Color(0xFF168BFF);

class TVPremium extends StatelessWidget {
  const TVPremium({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'TV PREMIUM',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: blue,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        // High-contrast focus feedback for Android TV remotes and keyboards.
        focusColor: blue.withValues(alpha: 0.32),
        hoverColor: blue.withValues(alpha: 0.18),
        splashColor: blue.withValues(alpha: 0.22),
      ),
      home: const MainScreen(),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int selected = 0;
  String search = '';
  final searchController = TextEditingController();
  void navigate(int i) {
    searchController.clear();
    setState(() { selected = i; search = ''; movieGenre = 'All'; openOnly = tmdbKey.isEmpty; });
  }

  String liveCategory = 'International';
  String liveGroup = 'All';
  bool favoritesOnly = false;
  int _loadRequest = 0;
  Timer? _refreshTimer;
  SharedPreferences? _prefs;
  final Map<String, IPTVChannel> savedChannels = {};
  String? customPlaylist;
  final Map<String, String> extraPlaylists = {};
  final Map<String, String> webSources = {'Plex': 'https://watch.plex.tv/', 'ARTE': 'https://www.arte.tv/', 'Blender Studio': 'https://studio.blender.org/films/'};
  final Map<String, List<IPTVChannel>> vodSources = {};
  bool refreshingVod = false;
  int vodRequest = 0;
  String vodStatus = '';
  bool playlistMode = true;

  String tmdbKey = '';
  String epgSourceUrl = '';
  EpgGuide? epgGuide;
  bool loadingEpg = false;
  int _epgRequest = 0;
  Timer? _epgRefreshTimer;
  Timer? _epgReloadTimer;
  bool openOnly = false;
  Map<String, String> get sources => {
    ...playlists,
    ...extraPlaylists,
    if (customPlaylist != null) 'My playlist': customPlaylist!,
  };

  Future<void> restorePreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        tmdbKey = prefs.getString('tmdbKey') ?? '';
        epgSourceUrl = prefs.getString('epgSourceUrl') ?? '';
        customPlaylist = prefs.getString('customPlaylist');
        for (final entry in ['extraPlaylists', 'webSources']) {
          try {
            final raw = prefs.getString(entry);
            if (raw != null) {
              final target = entry == 'extraPlaylists' ? extraPlaylists : webSources;
              target.clear();
              target.addAll(Map<String, String>.from(jsonDecode(raw) as Map));
            }
          } catch (_) {}
        }
        for (final raw in prefs.getStringList('savedChannels') ?? <String>[]) {
          try {
            final data = jsonDecode(raw) as Map<String, dynamic>;
            final c = IPTVChannel(name: data['name'] as String,
              group: data['group'] as String, url: data['url'] as String,
              logo: data['logo'] as String?,
              headers: Map<String, String>.from(data['headers'] as Map? ?? {}));
            final updated = openMovies.where((m) => m.name == c.name && c.url.contains('gtv-videos-bucket')).toList();
            final item = updated.isEmpty ? c : updated.first;
            savedChannels[item.url] = item;
          } catch (_) {}
        }
      });
      refreshVod();
      if (epgSourceUrl.isNotEmpty) loadEpg();
    } catch (_) {}
  }

  Future<void> toggleChannel(IPTVChannel c) async {
    setState(() {
      if (savedChannels.containsKey(c.url)) {
        savedChannels.remove(c.url);
      } else {
        savedChannels[c.url] = c;
      }
    });
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setStringList('savedChannels', savedChannels.values.map((c) =>
        jsonEncode({'name': c.name, 'group': c.group, 'url': c.url, 'logo': c.logo, 'headers': c.headers})).toList());
    } catch (_) {
      if (mounted) showMessage('Could not save favorites.');
    }
  }

  Future<void> loadEpg() async {
    final request = ++_epgRequest;
    final source = epgSourceUrl;
    if (source.isEmpty) {
      if (mounted) setState(() { epgGuide = null; loadingEpg = false; });
      return;
    }
    if (mounted) setState(() => loadingEpg = true);
    final service = EpgService();
    try {
      final guide = await service.loadFromUrl(source);
      if (mounted && request == _epgRequest) setState(() => epgGuide = guide);
    } catch (_) {
      if (mounted && request == _epgRequest) {
        showMessage('EPG could not be loaded. Check the XMLTV URL.');
      }
    } finally {
      service.dispose();
      if (mounted && request == _epgRequest) setState(() => loadingEpg = false);
    }
  }

  Future<void> configureEpg() async {
    var input = epgSourceUrl;
    final value = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('XMLTV / EPG source'),
      content: TextFormField(initialValue: input, onChanged: (v) => input = v,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(hintText: 'https://example.com/guide.xml')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Remove')),
        FilledButton(onPressed: () => Navigator.pop(ctx, input.trim()), child: const Text('Save'))],
    ));
    if (!mounted || value == null) return;
    final uri = value.isEmpty ? null : Uri.tryParse(value);
    if (value.isNotEmpty && (uri == null || (uri.scheme != 'https' && uri.scheme != 'http') || uri.host.isEmpty)) {
      showMessage('Enter a valid HTTP or HTTPS XMLTV URL.');
      return;
    }
    _epgRequest++;
    setState(() { epgSourceUrl = value; epgGuide = null; loadingEpg = false; });
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setString('epgSourceUrl', value);
    } catch (_) {
      if (mounted) showMessage('EPG source could not be saved.');
    }
    if (value.isNotEmpty) await loadEpg();
  }

  Future<void> connectPlaylist() async {
    String input = customPlaylist ?? '';
    final value = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Connect M3U / FG Code'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(initialValue: input, onChanged: (v) => input = v,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(hintText: 'FG Code or HTTPS M3U URL')),
        const SizedBox(height: 8),
        const Text('Enter your own FG Code, or paste an authorized M3U playlist URL.',
          style: TextStyle(color: Colors.white60, fontSize: 12)),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, input.trim()), child: const Text('Connect'))],
    ));
    if (!mounted || value == null) return;
    final entered = value.trim();
    final uri = Uri.tryParse(entered);
    final isCode = RegExp(r'^[A-Za-z0-9]+

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _epgRefreshTimer?.cancel();
    _epgReloadTimer?.cancel();
    _epgRequest++;
    searchController.dispose();
    super.dispose();
  }

  bool loadingChannels = false;
  String? channelError;
  List<IPTVChannel> liveChannels = [];

  static const Map<String, String> playlists = {
    'Algeria': 'https://iptv-org.github.io/iptv/countries/dz.m3u',
    'Tunisia': 'https://iptv-org.github.io/iptv/countries/tn.m3u',
    'Egypt': 'https://iptv-org.github.io/iptv/countries/eg.m3u',
    'Spain': 'https://iptv-org.github.io/iptv/countries/es.m3u',
    'UK': 'https://iptv-org.github.io/iptv/countries/uk.m3u',
    'Morocco': 'https://iptv-org.github.io/iptv/countries/ma.m3u',
    'France': 'https://iptv-org.github.io/iptv/countries/fr.m3u',
    'News': 'https://iptv-org.github.io/iptv/categories/news.m3u',
    'Kids': 'https://iptv-org.github.io/iptv/categories/kids.m3u',
    'Music': 'https://iptv-org.github.io/iptv/categories/music.m3u',
    'Sports': 'https://iptv-org.github.io/iptv/categories/sports.m3u',
    'French': 'https://iptv-org.github.io/iptv/languages/fra.m3u',
    'Arabic': 'https://iptv-org.github.io/iptv/languages/ara.m3u',
    'International': 'https://iptv-org.github.io/iptv/index.m3u',
  };

  @override
  void initState() {
    super.initState();
    restorePreferences();
    loadChannels();
    _epgRefreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && selected == 1 && epgGuide != null) setState(() {});
    });
    _epgReloadTimer = Timer.periodic(const Duration(hours: 6), (_) {
      if (mounted && epgSourceUrl.isNotEmpty && !loadingEpg) loadEpg();
    });
    _refreshTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      if (mounted && selected == 1 && !loadingChannels) loadChannels();
    });
  }

  Future<List<dynamic>> apiList(String name) async {
    final response = await http.get(Uri.parse('https://iptv-org.github.io/api/$name.json')).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw Exception('API unavailable');
    return jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
  }

  Future<void> loadChannels() async {
    final request = ++_loadRequest;
    final category = liveCategory;
    final source = sources[category]!;
    final cacheKey = 'playlist46:$source';
    setState(() { loadingChannels = true; channelError = null; liveChannels = []; });
    String? cached;
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      cached = prefs.getString(cacheKey);
    } catch (_) {}
    if (!mounted || request != _loadRequest) return;
    if (cached != null) {
      final items = parseM3U(cached);
      if (items.isNotEmpty) setState(() { liveChannels = items; loadingChannels = false; });
    }
    try {
      final response = await http.get(Uri.parse(source)).timeout(const Duration(seconds: 45));
      if (response.statusCode != 200) throw Exception('Playlist unavailable');
      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      var parsed = parseM3U(body);
      if (parsed.isEmpty) throw Exception('Empty playlist');
      try { await prefs?.setString(cacheKey, body); } catch (_) {}
      if (!mounted || request != _loadRequest) return;
      setState(() { liveChannels = parsed; loadingChannels = false; });
      if (!playlists.containsKey(category)) return;
      try {
        final data = await Future.wait([apiList('streams'), apiList('logos')]);
        final streams = <String, List<Map<String, dynamic>>>{};
        final logos = <String, String>{};
        for (final row in data[0].whereType<Map<String, dynamic>>()) {
          final id = row['channel'];
          if (id is String) streams.putIfAbsent(id, () => []).add(row);
        }
        for (final row in data[1].whereType<Map<String, dynamic>>()) {
          final id = row['channel']; final url = row['url'];
          if (id is String && url is String && url.startsWith('https://')) logos.putIfAbsent(id, () => url);
        }
        final allowedById = <String, Set<String>>{};
        final feedsById = <String, List<IPTVChannel>>{};
        for (final p in parsed) {
          if (p.channelId.isNotEmpty) {
            allowedById.putIfAbsent(p.channelId, () => <String>{}).add(p.url);
            feedsById.putIfAbsent(p.channelId, () => []).add(p);
          }
        }
        parsed = parsed.map((c) {
          final rows = streams[c.channelId] ?? [];
          final matches = rows.where((r) => r['url'] == c.url);
          final primary = matches.isEmpty ? null : matches.first;
          Map<String, String> headersFor(Map<String, dynamic> r) => {
            if (r['user_agent'] is String && (r['user_agent'] as String).isNotEmpty) 'User-Agent': r['user_agent'] as String,
            if (r['referrer'] is String && (r['referrer'] as String).isNotEmpty) 'Referer': r['referrer'] as String,
          };
          final alternatives = <IPTVChannel>[];
          // Only use alternative feeds already present in the selected playlist.
          final allowed = allowedById[c.channelId] ?? <String>{};
          for (final r in rows) {
            final url = r['url'];
            if (url is String && url != c.url && url.startsWith('https://') && allowed.contains(url)) {
              alternatives.add(IPTVChannel(name: c.name, group: c.group, url: url, headers: headersFor(r)));
              if (alternatives.length == 4) break;
            }
          }
          for (final other in (feedsById[c.channelId] ?? <IPTVChannel>[]).where((p) => p.url != c.url)) {
            if (alternatives.length >= 4) break;
            if (!alternatives.any((a) => a.url == other.url)) alternatives.add(other);
          }
          return IPTVChannel(name: c.name, group: c.group, url: c.url, channelId: c.channelId,
            logo: logos[c.channelId] ?? c.logo, headers: {...c.headers, if (primary != null) ...headersFor(primary)}, alternatives: alternatives);
        }).toList();
        if (!mounted || request != _loadRequest) return;
        setState(() => liveChannels = parsed);
      } catch (_) { /* M3U remains usable if metadata is unavailable. */ }
    } catch (_) {
      if (!mounted || request != _loadRequest) return;
      setState(() { loadingChannels = false; if (liveChannels.isEmpty) channelError = 'Could not load channels. Check your internet and try again.'; });
    }
  }

  List<IPTVChannel> parseM3U(String content) {
    final result = <String, IPTVChannel>{};
    String? name, logo;
    String group = 'Live TV', id = '';
    var headers = <String, String>{};
    for (final raw in content.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.startsWith('#EXTINF')) {
        final comma = line.lastIndexOf(',');
        name = comma >= 0 ? line.substring(comma + 1).trim() : 'Unknown channel';
        group = RegExp(r'group-title="([^"]*)"').firstMatch(line)?.group(1) ?? 'Live TV';
        logo = RegExp(r'tvg-logo="([^"]*)"').firstMatch(line)?.group(1);
        id = RegExp(r'tvg-id="([^"]*)"').firstMatch(line)?.group(1) ?? '';
        headers = {};
      } else if (line.startsWith('#EXTVLCOPT:http-user-agent=')) {
        headers['User-Agent'] = line.substring('#EXTVLCOPT:http-user-agent='.length);
      } else if (line.startsWith('#EXTVLCOPT:http-referrer=')) {
        headers['Referer'] = line.substring('#EXTVLCOPT:http-referrer='.length);
      } else if (name != null && line.isNotEmpty && !line.startsWith('#')) {
        if (line.startsWith('https://') || line.startsWith('http://')) {
          result[line] = IPTVChannel(name: name, group: group, url: line, logo: logo, channelId: id, headers: Map.of(headers));
        }
        name = null;
      }
    }
    return result.values.toList();
  }

  final menus = [
    'Home',
    'Live TV',
    'Movies',
    'Series',
    'Favorites',
    'Settings',
  ];

  final icons = [
    Icons.home_rounded,
    Icons.live_tv_rounded,
    Icons.movie_rounded,
    Icons.video_library_rounded,
    Icons.favorite_rounded,
    Icons.settings_rounded,
  ];

  static const openMovies = [
    IPTVChannel(name: 'Big Buck Bunny', group: 'Comedy', url: 'https://upload.wikimedia.org/wikipedia/commons/transcoded/c/c0/Big_Buck_Bunny_4K.webm/Big_Buck_Bunny_4K.webm.720p.vp9.webm', logo: 'https://upload.wikimedia.org/wikipedia/commons/thumb/c/c0/Big_Buck_Bunny_4K.webm/640px--Big_Buck_Bunny_4K.webm.jpg'),
    IPTVChannel(name: 'Sintel', group: 'Fantasy', url: 'https://upload.wikimedia.org/wikipedia/commons/transcoded/f/f1/Sintel_movie_4K.webm/Sintel_movie_4K.webm.720p.vp9.webm', logo: 'https://upload.wikimedia.org/wikipedia/commons/thumb/f/f1/Sintel_movie_4K.webm/640px--Sintel_movie_4K.webm.jpg'),
    IPTVChannel(name: 'Tears of Steel', group: 'Sci-Fi', url: 'https://download.blender.org/demo/movies/ToS/tears_of_steel_720p.mov'),
    IPTVChannel(name: 'Elephants Dream', group: 'Animation', url: 'https://download.blender.org/ED/elephantsdream-720-h264-st-aac.mov'),
    IPTVChannel(name: 'Spring', group: 'Fantasy', url: 'https://upload.wikimedia.org/wikipedia/commons/transcoded/a/a5/Spring_-_Blender_Open_Movie.webm/Spring_-_Blender_Open_Movie.webm.720p.vp9.webm', logo: 'https://upload.wikimedia.org/wikipedia/commons/thumb/a/a5/Spring_-_Blender_Open_Movie.webm/640px--Spring_-_Blender_Open_Movie.webm.jpg'),
  ];
  static const movieDescriptions = [
    'A rabbit defends his peaceful forest.',
    'A traveler searches for her dragon.',
    'A futuristic robotic threat.',
    'A surreal mechanical world.',
    'A shepherd girl encounters ancient spirits.',
  ];
  static const movieLicenses = [
    '3.0',
    '3.0',
    '3.0',
    '2.5',
    '4.0',
  ];
  String movieGenre = 'All';

  static const seriesPoster = 'https://morevnaproject.org/wp-content/uploads/2022/05/2015-12-29_landscape-cover-for-the-website-1024x639.png';
  static const episodeTitles = <int, String>{
    3: 'The Secret Ingredients', 4: 'Stroke of Genius',
    5: 'Special holiday episode', 6: 'The Potion Contest',
  };
  static const playableEpisode = IPTVChannel(
    name: 'Pepper & Carrot - Episode 6: The Potion Contest',
    group: 'Series / Animation',
    url: 'https://upload.wikimedia.org/wikipedia/commons/7/79/Morevna_Project_-_Pepper%26Carrot_%28animated_comic%29_-_Episode_6_-_The_Potion_Contest.webm', logo: seriesPoster,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = constraints.maxWidth < 650;

        return Scaffold(
          body: FocusTraversalGroup(
            policy: ReadingOrderTraversalPolicy(),
            child: SafeArea(
            child: Row(
              children: [
                if (!mobile) sidebar(),
                Expanded(
                  child: Column(
                    children: [
                      topBar(mobile),
                      Expanded(child: page(mobile)),
                    ],
                  ),
                ),
              ],
            ),
            ),
          ),
          bottomNavigationBar: mobile ? bottomBar() : null,
        );
      },
    );
  }

  Widget sidebar() {
    return Container(
      width: 205,
      color: const Color(0xFF0C1528),
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 25,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '▶ TV PREMIUM',
            style: TextStyle(
              color: blue,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 40),
          ...List.generate(menus.length, (i) {
            return menuItem(i);
          }),
          const Spacer(),
          const Text(
            'PREMIUM EXPERIENCE',
            style: TextStyle(color: Colors.white38, fontSize: 10),
          ),
          const SizedBox(height: 8),
          const Text(
            'Version 6.0',
            style: TextStyle(color: Colors.white54),
          ),
        ],
      ),
    );
  }

  Widget menuItem(int i) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Focus(
        onFocusChange: (value) {
          // Focus alone does not change pages.
        },
        child: InkWell(
          autofocus: i == 0,
          onTap: () => navigate(i),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            decoration: BoxDecoration(
              color: selected == i
                  ? blue.withValues(alpha: 0.85)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(icons[i], size: 21),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    menus[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget bottomBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0C1528),
        border: Border(top: BorderSide(color: Colors.white10)),
      ),
      child: NavigationBar(
        backgroundColor: const Color(0xFF0C1528),
        indicatorColor: blue.withValues(alpha: 0.25),
        selectedIndex: selected,
        onDestinationSelected: navigate,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.live_tv_outlined),
            label: 'Live',
          ),
          NavigationDestination(
            icon: Icon(Icons.movie_outlined),
            label: 'Movies',
          ),
          NavigationDestination(
            icon: Icon(Icons.video_library_outlined),
            label: 'Series',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_outline),
            label: 'Favorites',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget topBar(bool mobile) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: mobile ? 16 : 28,
        vertical: 16,
      ),
      child: Row(
        children: [
          if (mobile)
            const Icon(Icons.play_circle_fill, color: blue, size: 28),
          if (mobile) const SizedBox(width: 8),
          Expanded(
            child: Text(
              mobile ? 'TV PREMIUM' : menus[selected],
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          SizedBox(
            width: mobile ? 125 : 220,
            height: 42,
            child: TextField(
              controller: searchController,
              onChanged: (value) {
                setState(() => search = value);
              },
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search...',
                prefixIcon: const Icon(Icons.search, size: 18),
                filled: true,
                fillColor: panel,
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget page(bool mobile) {
    switch (selected) {
      case 1:
        return liveTvPage(mobile);
      case 2:
        return catalogPage(mobile, false);
      case 3:
        return catalogPage(mobile, true);
      case 4:
        return favoritesPage(mobile);
      case 5:
        return settingsPage(mobile);
      default:
        return homePage(mobile);
    }
  }

  Widget homePage(bool mobile) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            height: mobile ? 190 : 230,
            padding: EdgeInsets.all(mobile ? 20 : 30),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF1456A4),
                  Color(0xFF101B38),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'WELCOME TO',
                  style: TextStyle(
                    color: Color(0xFF80C5FF),
                    letterSpacing: 2,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'TV PREMIUM',
                  style: TextStyle(
                    fontSize: mobile ? 27 : 36,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Entertainment Without Limits.',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          const Text(
            'EXPLORE CATEGORIES',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: mobile ? 2 : 3,
            childAspectRatio: mobile ? 1.5 : 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            children: [
              categoryCard('Live TV', Icons.live_tv, 1),
              categoryCard('Movies', Icons.movie, 2),
              categoryCard('Series', Icons.video_library, 3),
              categoryCard('Favorites', Icons.favorite, 4),
              categoryCard('Settings', Icons.settings, 5),
              categoryCard('Home', Icons.home, 0),
            ],
          ),
          const SizedBox(height: 25),
          const Text(
            'YOUR ENTERTAINMENT HUB',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text(
            'Connect your authorized playlist to start watching.',
            style: TextStyle(color: Colors.white54),
          ),
        ],
      ),
    );
  }

  Widget categoryCard(String title, IconData icon, int target) {
    return InkWell(
      onTap: () {
        navigate(target);
      },
      borderRadius: BorderRadius.circular(15),
      child: Container(
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: blue, size: 27),
            const SizedBox(height: 9),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget liveTvPage(bool mobile) {
    final query = search.trim().toLowerCase();
    final available = liveChannels.where((channel) => playlists.containsKey(liveCategory) || mediaKind(channel) == 0).toList();
    final groups = available.map((channel) => channel.group.trim()).where((group) => group.isNotEmpty).toSet().toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final filtered = available.where((channel) =>
        (!favoritesOnly || savedChannels.containsKey(channel.url)) &&
        (liveGroup == 'All' || channel.group.trim() == liveGroup) &&
        (channel.name.toLowerCase().contains(query) || channel.group.toLowerCase().contains(query))).toList();
    return Padding(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          pageTitle('Live TV'),
          const SizedBox(height: 12),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(

            children: sources.keys.map((category) => ChoiceChip(
              label: Text(category),
              selected: liveCategory == category,
              onSelected: (value) {
                if (!value || liveCategory == category) return;
                setState(() { liveCategory = category; liveGroup = 'All'; });
                loadChannels();
              },
            )).toList(),
          )),
          if (groups.isNotEmpty) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
              ChoiceChip(label: const Text('All'), selected: liveGroup == 'All', onSelected: (_) => setState(() => liveGroup = 'All')),
              const SizedBox(width: 6),
              ...groups.map((group) => Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(
                label: Text(group, maxLines: 1, overflow: TextOverflow.ellipsis),
                selected: liveGroup == group,
                onSelected: (_) => setState(() => liveGroup = group),
              ))),
            ])),
          ],
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('${filtered.length} channels · ${liveGroup == 'All' ? 'All groups' : liveGroup}')),
            FilterChip(
              avatar: Icon(favoritesOnly ? Icons.favorite : Icons.favorite_border, size: 16),
              label: const Text('Favorites'),
              selected: favoritesOnly,
              onSelected: (value) => setState(() => favoritesOnly = value),
            ),
            const SizedBox(width: 8),
            IconButton(onPressed: loadingChannels ? null : loadChannels,
                tooltip: 'Refresh channels', icon: const Icon(Icons.refresh)),
          ]),
          Expanded(child: loadingChannels
              ? const Center(child: CircularProgressIndicator())
              : channelError != null
                  ? Center(child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(channelError!, textAlign: TextAlign.center),
                        ElevatedButton(onPressed: loadChannels, child: const Text('Retry')),
                      ],
                    ))
                  : filtered.isEmpty ? emptyState('No channels found')
                  : GridView.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: mobile ? 1 : 2,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        mainAxisExtent: 112,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (context, i) => liveChannelCard(filtered[i], queue: filtered),
                    )),
        ],
      ),
    );
  }

  Widget liveChannelCard(IPTVChannel channel, {List<IPTVChannel>? queue}) {
    return Material(
      color: panel,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ChannelPlayerPage(channel: channel, queue: queue, onDemand: mediaKind(channel) != 0),
        )),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            SizedBox(width: 45, height: 45,
              child: channel.logo != null && channel.logo!.isNotEmpty
                  ? Image.network(channel.logo!, fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(Icons.live_tv, color: blue))
                  : const Icon(Icons.live_tv, color: blue)),
            const SizedBox(width: 12),
            Expanded(child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(channel.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(channel.group, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54, fontSize: 12)),
                if (epgGuide?.nowPlaying(channel.channelId, DateTime.now().toUtc()) case final current?)
                  Text('NOW: ${current.title}', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.lightBlueAccent, fontSize: 11)),
                if (epgGuide?.nextProgramme(channel.channelId, DateTime.now().toUtc()) case final next?)
                  Text('NEXT: ${next.title}', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white38, fontSize: 10)),
              ],
            )),
            IconButton(tooltip: 'Favorite', onPressed: () => toggleChannel(channel),
              icon: Icon(savedChannels.containsKey(channel.url) ? Icons.favorite : Icons.favorite_border,
                color: savedChannels.containsKey(channel.url) ? Colors.redAccent : Colors.white54)),
            const Icon(Icons.play_circle_outline, color: blue),
          ]),
        ),
      ),
    );
  }

  Future<void> configureTmdb() async {
    String value = tmdbKey;
    final key = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('TMDB API key'),
      content: TextFormField(initialValue: value, obscureText: true, onChanged: (v) => value = v,
        decoration: const InputDecoration(labelText: 'API key (v3)')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, value.trim()), child: const Text('Save'))],
    ));
    if (!mounted || key == null) return;
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString('tmdbKey', key);
    if (!mounted) return;
    if (!saved) { showMessage('Could not save TMDB key.'); return; }
    setState(() { tmdbKey = key; openOnly = key.isEmpty; });
  }

  Widget catalogPage(bool mobile, bool tv) {
    return Column(children: [
      Wrap(children: [
        ChoiceChip(label: const Text('My playlists'), selected: playlistMode, onSelected: (_) => setState(() => playlistMode = true)),
        ChoiceChip(label: const Text('Open / TMDB'), selected: !playlistMode, onSelected: (_) => setState(() => playlistMode = false)),
        TextButton(onPressed: () => openWebSources(), child: const Text('Web sources')),
      ]),
      Expanded(child: playlistMode ? vodPage(mobile, tv) : originalCatalogPage(mobile, tv)),
    ]);
  }

  Widget originalCatalogPage(bool mobile, bool tv) {
    if (openOnly || tmdbKey.isEmpty) {
      return Column(children: [
      Wrap(alignment: WrapAlignment.center, children: [
        TextButton(onPressed: configureTmdb, child: const Text('TMDB key')),
        TextButton(onPressed: tmdbKey.isEmpty ? null : () => setState(() => openOnly = false), child: const Text('TMDB catalogue')),
        TextButton(onPressed: () => launchUrl(Uri.https('watch.plex.tv', tv ? '/tv' : '/movies'), mode: LaunchMode.externalApplication), child: const Text('Plex – free options')),
      ]),
      Expanded(child: tv ? seriesPage(mobile) : moviesPage(mobile)),
      ]);
    }
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        TextButton(onPressed: configureTmdb, child: const Text('TMDB key')),
        TextButton(onPressed: () => setState(() => openOnly = true), child: const Text('Open films / series')),
      ]),
      Expanded(child: TmdbCatalog(key: ValueKey('${tv}_$tmdbKey'), apiKey: tmdbKey, tv: tv, query: search, mobile: mobile, playlistItems: vodSources.values.expand((items) => items).toList())),
    ]);
  }

  Widget moviesPage(bool mobile) {
    final query = search.trim().toLowerCase();
    final items = openMovies.where((c) =>
      (movieGenre == 'All' || c.group == movieGenre) &&
      (c.name.toLowerCase().contains(query) || c.group.toLowerCase().contains(query))).toList();
    return Padding(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: pageTitle('Movies')), IconButton(tooltip: 'Reset filters', onPressed: () { searchController.clear(); setState(() { search = ''; movieGenre = 'All'; }); }, icon: const Icon(Icons.refresh))]),
        const Text('Open films by Blender Foundation', style: TextStyle(color: Colors.white54)),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children:
          ['All', 'Animation', 'Comedy', 'Fantasy', 'Sci-Fi'].map((g) => Padding(
            padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(g),
              selected: movieGenre == g, onSelected: (_) => setState(() => movieGenre = g)))).toList())),
        const SizedBox(height: 12),
        Expanded(child: items.isEmpty ? emptyState('No movies found') : GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: mobile ? 2 : 4,
            crossAxisSpacing: 12, mainAxisSpacing: 12, mainAxisExtent: 220),
          itemCount: items.length, itemBuilder: (_, i) {
            final c = items[i];
            return Material(color: panel, borderRadius: BorderRadius.circular(15), clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: () => showMovie(c), child: Column(children: [
                Expanded(child: SizedBox(width: double.infinity, child: movieArtwork(c))),
                Padding(padding: const EdgeInsets.all(8), child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(tooltip: 'Play', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: c, queue: openMovies, onDemand: true))), icon: const Icon(Icons.play_circle, color: blue)),
                  IconButton(tooltip: 'Favorite', onPressed: () => toggleChannel(c), icon: Icon(savedChannels.containsKey(c.url) ? Icons.favorite : Icons.favorite_border, color: Colors.redAccent)),
                ]),
              ])));
          })),
      ]),
    );
  }

  Widget movieArtwork(IPTVChannel c) {
    final fallback = Container(
      decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF1456A4), panel], begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: Center(child: Padding(padding: const EdgeInsets.all(12), child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.movie, size: 36, color: Colors.white70),
        const SizedBox(height: 8),
        Text(c.name, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
      ]))),
    );
    return c.logo == null ? fallback : Image.network(c.logo!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback);
  }

  void showMovie(IPTVChannel c) {
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text(c.name),
      content: Text('${movieDescriptions[openMovies.indexOf(c)]}\n\nBlender Foundation / Blender Institute. Creative Commons Attribution ${movieLicenses[openMovies.indexOf(c)]}. Source: https://studio.blender.org/films/\nLicense: https://creativecommons.org/licenses/by/${movieLicenses[openMovies.indexOf(c)]}/'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        FilledButton.icon(onPressed: () { Navigator.pop(ctx); Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: c, queue: openMovies, onDemand: true))); }, icon: const Icon(Icons.play_arrow), label: const Text('Play'))],
    ));
  }

  Widget seriesPage(bool mobile) {
    final query = search.trim().toLowerCase();
    final matches = 'pepper & carrot animation fantasy'.contains(query) ||
        episodeTitles.values.any((t) => t.toLowerCase().contains(query));
    return Padding(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: pageTitle('Series')), IconButton(tooltip: 'Reset filters', onPressed: () { searchController.clear(); setState(() => search = ''); }, icon: const Icon(Icons.refresh))]), const SizedBox(height: 12),
        Expanded(child: !matches ? emptyState('No series found') : ListView(children: [
          Material(color: panel, borderRadius: BorderRadius.circular(15),
            clipBehavior: Clip.antiAlias, child: InkWell(onTap: showSeries,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(height: 180, width: double.infinity, child: Image.network(seriesPoster,
                  fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.video_library, size: 64, color: blue))),
                const Padding(padding: EdgeInsets.all(12), child: Text('Pepper & Carrot', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
                const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('Animation / Fantasy • 4 released episodes')),
                const Padding(padding: EdgeInsets.all(12), child: Text('View episodes', style: TextStyle(color: blue))),
              ]))),
        ])),
      ]),
    );
  }

  void showSeries() {
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Pepper & Carrot'),
      content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('A young witch and her cat explore a magical world.'),
          const SizedBox(height: 12),
          const Text('Released episodes', style: TextStyle(fontWeight: FontWeight.bold)),
          ...episodeTitles.entries.map((e) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Episode ${e.key}: ${e.value}'),
            subtitle: Text(e.key == 6 ? 'In-app player' : 'Official source page'),
            trailing: Icon(e.key == 6 ? Icons.play_circle : Icons.info_outline, color: blue),
            onTap: () {
              if (e.key == 6) {
                Navigator.pop(ctx);
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: playableEpisode, onDemand: true)));
              } else {
                showDialog<void>(context: ctx, builder: (info) => AlertDialog(
                  title: Text(e.value),
                  content: SelectableText('Direct video not verified. Copy this official page into your browser:\nhttps://morevnaproject.org/pepper-and-carrot/episode-${e.key}/'),
                  actions: [TextButton(onPressed: () => Navigator.pop(info), child: const Text('Close'))],
                ));
              }
            },
          )),
          const SizedBox(height: 8),
          const SelectableText('Credits: Morevna Project, David Revoy, Nikolai Mamashev and Gregoire Lourme. Episode 6: CC BY-SA 4.0. Source: Wikimedia Commons / Morevna Project. https://creativecommons.org/licenses/by-sa/4.0/'),
        ],
      ))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        TextButton.icon(onPressed: () { toggleChannel(playableEpisode); Navigator.pop(ctx); }, icon: const Icon(Icons.favorite_border), label: const Text('Toggle episode 6 favorite'))],
    ));
  }

  Widget favoritesPage(bool mobile) {
    final filtered = savedChannels.values.where((c) =>
      c.name.toLowerCase().contains(search.toLowerCase())).toList();
    return Padding(padding: EdgeInsets.all(mobile ? 16 : 28), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        pageTitle('Favorites'), const SizedBox(height: 18),
        Expanded(child: filtered.isEmpty ? emptyState('Your favorite channels, movies and episodes will appear here') :
          GridView.builder(gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: mobile ? 1 : 2, mainAxisExtent: 90,
            crossAxisSpacing: 14, mainAxisSpacing: 14), itemCount: filtered.length,
            itemBuilder: (_, i) => liveChannelCard(filtered[i], queue: filtered))),
      ],
    ));
  }

  Widget settingsPage(bool mobile) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          pageTitle('Settings'),
          ListTile(leading: const Icon(Icons.playlist_add), title: const Text('Manage M3U sources'), onTap: () => manageSources(false)),
          ListTile(leading: const Icon(Icons.language), title: const Text('Manage web sources'), onTap: () => manageSources(true)),
          ListTile(leading: const Icon(Icons.public), title: const Text('Open web sources'), onTap: openWebSources),
          ListTile(leading: const Icon(Icons.key), title: const Text('TMDB API key'), subtitle: Text(tmdbKey.isEmpty ? 'Not configured' : 'Configured on this device'), onTap: configureTmdb),
          ListTile(leading: const Icon(Icons.event_note), title: const Text('XMLTV / EPG guide'), subtitle: Text(epgSourceUrl.isEmpty ? 'Not configured' : loadingEpg ? 'Loading guide…' : '${epgGuide?.channels.length ?? 0} channels in guide'), onTap: configureEpg, trailing: IconButton(tooltip: 'Refresh EPG', onPressed: epgSourceUrl.isEmpty || loadingEpg ? null : loadEpg, icon: const Icon(Icons.refresh))),
          const SizedBox(height: 20),
          settingTile(
            Icons.playlist_play,
            'Playlist',
            customPlaylist == null ? 'Public playlists included' : 'Public + custom playlist',
          ),
          settingTile(
            Icons.language,
            'Language',
            'English',
          ),
          settingTile(
            Icons.high_quality,
            'Video quality',
            'Automatic',
          ),
          settingTile(
            Icons.info_outline,
            'About TV PREMIUM',
            'Version 6.0',
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: connectPlaylist,
            icon: const Icon(Icons.add),
            label: const Text('Connect playlist'),
            style: ElevatedButton.styleFrom(
              backgroundColor: blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 15,
              ),
            ),
          ),
        ],
      ),
    );
  }

  int mediaKind(IPTVChannel c) {
    final group = c.group.toLowerCase();
    final path = Uri.tryParse(c.url)?.path.toLowerCase() ?? '';
    if (RegExp(r'\b(series|séries|episodes|épisodes|tv shows)\b').hasMatch(group) || RegExp(r'\bs\d{1,2}e\d{1,3}\b', caseSensitive: false).hasMatch(c.name) || path.contains('/series/')) return 2;
    if (RegExp(r'\b(movies|films|vod|cinema|cinéma)\b').hasMatch(group) || path.contains('/movie/') || RegExp(r'\.(mp4|mkv|webm|mov)$').hasMatch(path)) return 1;
    return 0;
  }

  Future<void> refreshVod() async {
    final id = ++vodRequest;
    setState(() { refreshingVod = true; vodStatus = ''; });
    final all = {...extraPlaylists, if (customPlaylist != null) 'My playlist': customPlaylist!};
    final result = <String, List<IPTVChannel>>{};
    int failures = 0;
    await Future.wait(all.entries.map((e) async {
      try {
        final r = await http.get(Uri.parse(e.value)).timeout(const Duration(seconds: 35));
        if (r.statusCode != 200) throw Exception('HTTP error');
        final items = parseM3U(utf8.decode(r.bodyBytes, allowMalformed: true));
        if (items.isEmpty) throw Exception('Empty playlist');
        result[e.key] = items.where((c) => mediaKind(c) != 0).toList();
      } catch (_) { failures++; if (vodSources.containsKey(e.key)) result[e.key] = vodSources[e.key]!; }
    }));
    if (!mounted || id != vodRequest) return;
    setState(() { vodSources..clear()..addAll(result); refreshingVod = false; vodStatus = failures == 0 ? '' : '$failures source(s) unavailable'; });
  }

  Widget vodPage(bool mobile, bool tv) {
    final q = search.toLowerCase();
    final items = {for (final c in vodSources.values.expand((v) => v)) if (mediaKind(c) == (tv ? 2 : 1) && '${c.name} ${c.group}'.toLowerCase().contains(q)) c.url: c}.values.toList();
    return Column(children: [
      Wrap(children: [TextButton.icon(onPressed: () => manageSources(false), icon: const Icon(Icons.add), label: const Text('Add / manage M3U')), TextButton.icon(onPressed: refreshingVod ? null : refreshVod, icon: const Icon(Icons.refresh), label: const Text('Refresh')), Text('${items.length} titles')]),
      if (refreshingVod) const LinearProgressIndicator(),
      if (vodStatus.isNotEmpty) Text(vodStatus),
      Expanded(child: items.isEmpty ? Center(child: Text(refreshingVod ? 'Loading sources...' : 'Add an authorized VOD playlist or open Web sources.')) : GridView.builder(
        padding: const EdgeInsets.all(12), gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: mobile ? 2 : 4, mainAxisExtent: 210, crossAxisSpacing: 12, mainAxisSpacing: 12), itemCount: items.length,
        itemBuilder: (_, i) { final c = items[i]; return Card(child: InkWell(onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: c, queue: items, onDemand: true))), child: Column(children: [Expanded(child: SizedBox(width: double.infinity, child: movieArtwork(c))), Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis), IconButton(onPressed: () => toggleChannel(c), icon: Icon(savedChannels.containsKey(c.url) ? Icons.favorite : Icons.favorite_border))]))); },
      )),
    ]);
  }

  Future<void> manageSources(bool web) async {
    final map = web ? webSources : extraPlaylists;
    await showDialog<void>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
      title: Text(web ? 'Web sources' : 'M3U sources'),
      content: SizedBox(width: 500, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final e in map.entries.toList()) ListTile(title: Text(e.key), subtitle: Text(e.value, maxLines: 1, overflow: TextOverflow.ellipsis), onTap: () async { await editSource(web, e.key); if (ctx.mounted) update(() {}); }, trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () async { setState(() { map.remove(e.key); if (!web && liveCategory == e.key) liveCategory = 'International'; }); await saveSources(web); if (ctx.mounted) update(() {}); if (!web && mounted) { loadChannels(); refreshVod(); } })),
        TextButton.icon(onPressed: () async { await editSource(web, null); if (ctx.mounted) update(() {}); }, icon: const Icon(Icons.add), label: const Text('Add source')),
      ]))), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done'))],
    )));
  }

  Future<void> saveSources(bool web) async {
    try { final prefs = await SharedPreferences.getInstance(); await prefs.setString(web ? 'webSources' : 'extraPlaylists', jsonEncode(web ? webSources : extraPlaylists)); } catch (_) { if (mounted) showMessage('Could not save sources'); }
  }

  Future<void> editSource(bool web, String? old) async {
    final map = web ? webSources : extraPlaylists;
    String name = old ?? '', url = map[old] ?? '';
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Authorized source'), content: Column(mainAxisSize: MainAxisSize.min, children: [TextFormField(initialValue: name, decoration: const InputDecoration(labelText: 'Name'), onChanged: (v) => name = v), TextFormField(initialValue: url, decoration: const InputDecoration(labelText: 'HTTPS URL'), onChanged: (v) => url = v)]), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save'))]));
    if (!mounted || ok != true) return;
    name = name.trim(); url = url.trim(); final uri = Uri.tryParse(url);
    if (name.isEmpty || uri == null || uri.scheme != 'https' || uri.host.isEmpty || (!web && (playlists.containsKey(name) || name == 'My playlist'))) { showMessage('Invalid name or HTTPS URL'); return; }
    setState(() { if (old != null) map.remove(old); map[name] = url; if (!web && liveCategory == old) liveCategory = name; });
    await saveSources(web);
    if (!web && mounted) { loadChannels(); refreshVod(); }
  }

  void openWebSources() {
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(title: const Text('Web sources'), content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [for (final e in webSources.entries) ListTile(leading: const Icon(Icons.public), title: Text(e.key), onTap: () { Navigator.pop(ctx); Navigator.of(context).push(MaterialPageRoute(builder: (_) => WebSourcePage(title: e.key, url: e.value))); }), TextButton(onPressed: () { Navigator.pop(ctx); manageSources(true); }, child: const Text('Manage sources'))]))), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))]));
  }

  Widget settingTile(IconData icon, String title, String subtitle) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          Icon(icon, color: blue, size: 25),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.white54),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: Colors.white38),
        ],
      ),
    );
  }

  Widget pageTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 23,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget emptyState(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.video_library_outlined,
            size: 60,
            color: Colors.white24,
          ),
          const SizedBox(height: 14),
          Text(
            message,
            style: const TextStyle(color: Colors.white54),
          ),
        ],
      ),
    );
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF17345C),
      ),
    );
  }
}


class IPTVChannel {
  final String name;
  final String group;
  final String url;
  final String? logo;
  final String channelId;
  final Map<String, String> headers;
  final List<IPTVChannel> alternatives;

  const IPTVChannel({
    required this.name,
    required this.group,
    required this.url,
    this.logo,
    this.channelId = '',
    this.headers = const {},
    this.alternatives = const [],
  });
}

class ChannelPlayerPage extends StatefulWidget {
  final IPTVChannel channel;
  final List<IPTVChannel>? queue;
  final bool onDemand;
  const ChannelPlayerPage({super.key, required this.channel, this.queue, this.onDemand = false});
  @override
  State<ChannelPlayerPage> createState() => _ChannelPlayerPageState();
}

class _ChannelPlayerPageState extends State<ChannelPlayerPage> {
  VideoPlayerController? controller;
  String? error;
  int sourceIndex = 0;
  String playbackStatus = '';
  bool loading = true, full = false, advancingToNext = false;
  double volume = 1, previousVolume = 1;
  int request = 0;
  late final List<IPTVChannel> queue;
  late int index;
  IPTVChannel get current => queue[index];
  bool get vod => widget.onDemand || current.url.toLowerCase().endsWith('.mp4') || current.url.toLowerCase().endsWith('.webm') || current.url.toLowerCase().endsWith('.mov');
  @override
  void initState() {
    super.initState();
    queue = List.of(widget.queue ?? [widget.channel]);
    index = queue.indexWhere((c) => c.url == widget.channel.url);
    if (index < 0) { queue.add(widget.channel); index = queue.length - 1; }
    initializePlayer();
  }
  void handlePlaybackUpdate() {
    final active = controller;
    if (!mounted || !vod || advancingToNext || active == null || !active.value.isCompleted) return;
    if (index >= queue.length - 1) return;
    advancingToNext = true;
    change(1);
  }

  Future<void> initializePlayer() async {
    final id = ++request;
    final item = current;
    final old = controller;
    advancingToNext = false;
    old?.removeListener(handlePlaybackUpdate);
    setState(() { controller = null; loading = true; error = null; });
    await old?.dispose();
    final candidates = [item, ...item.alternatives];
    for (int attempt = 0; attempt < candidates.length; attempt++) {
      final candidate = candidates[(sourceIndex + attempt) % candidates.length];
      if (!mounted || id != request) return;
      setState(() => playbackStatus = 'Trying source ${attempt + 1}/${candidates.length}');
      VideoPlayerController? pending;
      try {
        final next = VideoPlayerController.networkUrl(Uri.parse(candidate.url), httpHeaders: candidate.headers);
        pending = next;
        await next.initialize().timeout(const Duration(seconds: 20));
        if (!mounted || id != request) { await next.dispose(); return; }
        await next.setVolume(volume);
        if (!mounted || id != request) { await next.dispose(); return; }
        setState(() { controller = next; loading = false; sourceIndex = (sourceIndex + attempt) % candidates.length; });
        next.addListener(handlePlaybackUpdate);
        await next.play();
        return;
      } catch (_) {
        try { await pending?.dispose(); } catch (_) {}
      }
    }
    if (!mounted || id != request) return;
    setState(() { loading = false; error = 'No available stream. Try another channel.'; });
  }
  void change(int delta) {
    if (queue.length < 2) return;
    index = (index + delta + queue.length) % queue.length;
    sourceIndex = 0;
    initializePlayer();
  }
  void setVolume(double v) {
    setState(() => volume = v);
    controller?.setVolume(v);
  }
  void toggleFull() {
    setState(() => full = !full);
    SystemChrome.setEnabledSystemUIMode(full ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }
  @override
  void dispose() {
    request++;
    controller?.removeListener(handlePlaybackUpdate);
    controller?.dispose();
    if (full) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }
  String formatPlaybackTime(Duration duration) {
    final totalSeconds = duration.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '${hours}:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final p = controller;
    return Scaffold(backgroundColor: Colors.black,
      appBar: full ? null : AppBar(title: Text(current.name, overflow: TextOverflow.ellipsis)),
      body: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.space): () {
            final active = controller;
            if (active == null || !active.value.isInitialized) return;
            if (active.value.isPlaying) {
              active.pause();
            } else {
              active.play();
            }
          },
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
            final active = controller;
            if (active == null || !active.value.isInitialized) return;
            if (vod) {
              final target = active.value.position - const Duration(seconds: 10);
              active.seekTo(target < Duration.zero ? Duration.zero : target);
            } else {
              change(-1);
            }
          },
          const SingleActivator(LogicalKeyboardKey.arrowRight): () {
            final active = controller;
            if (active == null || !active.value.isInitialized) return;
            if (vod) {
              final target = active.value.position + const Duration(seconds: 10);
              active.seekTo(target > active.value.duration ? active.value.duration : target);
            } else {
              change(1);
            }
          },
          const SingleActivator(LogicalKeyboardKey.arrowUp): () {
            setVolume((volume + 0.1).clamp(0.0, 1.0).toDouble());
          },
          const SingleActivator(LogicalKeyboardKey.arrowDown): () {
            setVolume((volume - 0.1).clamp(0.0, 1.0).toDouble());
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            Navigator.of(context).maybePop();
          },
        },
        child: Focus(
          autofocus: true,
          child: SafeArea(child: Column(children: [
        Expanded(child: Center(child: loading ? Column(mainAxisSize: MainAxisSize.min, children: [const CircularProgressIndicator(), const SizedBox(height: 12), Text(playbackStatus)]) : error != null ?
          SingleChildScrollView(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.error_outline, color: Colors.orange, size: 48),
            const Text('Playback failed. Source may be offline, restricted or unsupported.'),
            if (vod && (current.url.contains('wikimedia.org') || current.url.contains('download.blender.org'))) TextButton(onPressed: () => launchUrl(Uri.https(current.group.startsWith('Series') ? 'morevnaproject.org' : 'studio.blender.org', current.group.startsWith('Series') ? '/pepper-and-carrot/' : '/films/'), mode: LaunchMode.externalApplication), child: const Text('Open official source website')),
            Text(error!, maxLines: 5, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
            TextButton(onPressed: initializePlayer, child: const Text('Retry')),
          ])) : p == null ? const Text('No video') : AspectRatio(aspectRatio: p.value.aspectRatio > 0 ? p.value.aspectRatio : 16/9, child: VideoPlayer(p)))),
        if (p != null) ValueListenableBuilder<VideoPlayerValue>(valueListenable: p, builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
          if (v.hasError) TextButton(onPressed: () { sourceIndex = (sourceIndex + 1) % (current.alternatives.length + 1); initializePlayer(); }, child: const Text('Playback error – retry / next source')),
           if (v.isBuffering) const LinearProgressIndicator(),
          if (vod && v.duration.inMilliseconds > 0) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(formatPlaybackTime(v.position),
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  Text(formatPlaybackTime(v.duration),
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
            ),
            VideoProgressIndicator(p, allowScrubbing: true,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
          ],
          IconButton(tooltip: 'Play / Pause', onPressed: () { if (v.isPlaying) { p.pause(); } else { p.play(); } }, icon: Icon(v.isPlaying ? Icons.pause_circle : Icons.play_circle, size: 40)),
        ])),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(tooltip: 'Previous', onPressed: queue.length > 1 ? () => change(-1) : null, icon: const Icon(Icons.skip_previous)),
          IconButton(tooltip: 'Mute', onPressed: () { if (volume > 0) { previousVolume = volume; setVolume(0); } else { setVolume(previousVolume); } }, icon: Icon(volume == 0 ? Icons.volume_off : Icons.volume_up)),
          Flexible(child: SizedBox(width: 180, child: Slider(value: volume, onChanged: setVolume))),
          IconButton(tooltip: 'Next', onPressed: queue.length > 1 ? () => change(1) : null, icon: const Icon(Icons.skip_next)),
          IconButton(tooltip: 'Next stream source', onPressed: current.alternatives.isEmpty ? null : () { sourceIndex = (sourceIndex + 1) % (current.alternatives.length + 1); initializePlayer(); }, icon: const Icon(Icons.swap_horiz)),
          IconButton(tooltip: 'Full screen', onPressed: toggleFull, icon: Icon(full ? Icons.fullscreen_exit : Icons.fullscreen)),
        ]),
      ])),
        ),
      ),
    );
  }
}


class TmdbCatalog extends StatefulWidget {
  final String apiKey, query;
  final bool tv, mobile;
  final List<IPTVChannel> playlistItems;
  const TmdbCatalog({super.key, required this.apiKey, required this.query, required this.tv, required this.mobile, required this.playlistItems});
  @override
  State<TmdbCatalog> createState() => _TmdbCatalogState();
}
class _TmdbCatalogState extends State<TmdbCatalog> {
  Timer? debounce;
  int request = 0, page = 1, total = 1;
  bool busy = false;
  String? error;
  int genre = 0;
  bool freeOnly = false;
  List<Map<String, dynamic>> items = [], genres = [];
  String get kind => widget.tv ? 'tv' : 'movie';
  Future<Map<String, dynamic>> getData(String path, [Map<String, String> params = const {}]) async {
    final uri = Uri.https('api.themoviedb.org', '/3/$path', {'api_key': widget.apiKey, 'language': 'fr-FR', ...params});
    final r = await http.get(uri).timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw Exception('TMDB HTTP ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }
  @override
  void initState() { super.initState(); if (widget.apiKey.isNotEmpty) { load(); loadGenres(); } }
  Future<void> loadGenres() async {
    try {
      final data = await getData('genre/$kind/list');
      if (mounted) setState(() => genres = List<Map<String, dynamic>>.from(data['genres'] as List));
    } catch (_) {}
  }
  @override
  void didUpdateWidget(covariant TmdbCatalog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      debounce?.cancel(); request++;
      debounce = Timer(const Duration(milliseconds: 450), () { if (mounted && widget.apiKey.isNotEmpty) load(); });
    }
  }
  @override
  void dispose() { debounce?.cancel(); request++; super.dispose(); }
  Future<void> load({bool more = false}) async {
    final id = ++request;
    final nextPage = more ? page + 1 : 1;
    final q = widget.query.trim();
    setState(() { busy = true; error = null; if (!more) items = []; });
    try {
      final path = q.isNotEmpty ? 'search/$kind' : (genre != 0 || freeOnly) ? 'discover/$kind' : '$kind/popular';
      final data = await getData(path, {'page': '$nextPage', 'include_adult': 'false', if (q.isNotEmpty) 'query': q, if (q.isEmpty && genre != 0) 'with_genres': '$genre', if (q.isEmpty && freeOnly) ...{'watch_region': 'MA', 'with_watch_monetization_types': 'free|ads', 'sort_by': 'popularity.desc'}});
      final rows = List<Map<String, dynamic>>.from(data['results'] as List);
      if (!mounted || id != request) return;
      setState(() { items.addAll(rows); page = nextPage; total = (data['total_pages'] as num?)?.toInt() ?? 1; busy = false; });
    } catch (e) {
      if (mounted && id == request) setState(() { busy = false; error = e.toString().contains('HTTP 401') ? 'Invalid TMDB API key (401).' : 'TMDB unavailable. Check connection and retry.'; });
    }
  }
  String title(Map<String, dynamic> m) => (m['title'] ?? m['name'] ?? 'Unknown').toString();

  IPTVChannel? findMovieSource(Map<String, dynamic> movie) {
    final expectedTitles = {
      for (final value in [movie['title'], movie['original_title']])
        if (value is String && value.trim().isNotEmpty)
          value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim(),
    }..remove('');
    if (expectedTitles.isEmpty) return null;
    final releaseDate = (movie['release_date'] ?? '').toString();
    final year = releaseDate.length >= 4 ? releaseDate.substring(0, 4) : '';
    for (final channel in widget.playlistItems) {
      final group = channel.group.toLowerCase();
      final path = Uri.tryParse(channel.url)?.path.toLowerCase() ?? '';
      final isSeries = RegExp(r'\b(series|tv shows|episodes)\b').hasMatch(group) || RegExp(r'\bs\d{1,2}e\d{1,3}\b', caseSensitive: false).hasMatch(channel.name);
      final isMovie = RegExp(r'\b(movies|films|vod|cinema)\b').hasMatch(group) || RegExp(r'\.(mp4|mkv|webm|mov)$').hasMatch(path);
      if (isSeries || !isMovie) continue;
      final candidate = ' ${channel.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim()} ';
      if (!expectedTitles.any((title) => candidate.contains(' $title '))) continue;
      final sourceYear = RegExp(r'\b(19|20)\d{2}\b').firstMatch(channel.name)?.group(0);
      if (year.isNotEmpty && sourceYear != null && sourceYear != year) continue;
      return channel;
    }
    return null;
  }

  IPTVChannel? findEpisodeSource(String seriesTitle, int season, int episode) {
    if (season < 0 || episode < 1) return null;
    String normalize(String value) => value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    const stopWords = {'the', 'and', 'for', 'of', 'a', 'an', 'to', 'in', 'on'};
    final words = normalize(seriesTitle).split(' ')
        .where((word) => word.isNotEmpty && !stopWords.contains(word)).toList();
    if (words.isEmpty) return null;
    final episodePatterns = [
      RegExp(r'\bseason\s+0*' + season.toString() + r'\s+episode\s+0*' + episode.toString() + r'\b', caseSensitive: false),
      RegExp(r'\b' + season.toString() + r'x0*' + episode.toString() + r'\b', caseSensitive: false),
    ];
    for (final channel in widget.playlistItems) {
      final metadata = '${channel.name} ${channel.group}';
      final candidateWords = normalize(metadata).split(' ').toSet();
      if (!words.every(candidateWords.contains)) continue;
      if (episodePatterns.any((pattern) => pattern.hasMatch(metadata))) return channel;
    }
    return null;
  }

  Future<void> details(Map<String, dynamic> m) async {
    final id = m['id'];
    if (id is! int) return;
    final movieSource = widget.tv ? null : findMovieSource(m);
    final detailFuture = getData('$kind/$id');
    final providerFuture = getData('$kind/$id/watch/providers');
    final trailerFuture = getData('$kind/$id/videos');
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text(title(m)),
      content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text((m['overview'] ?? '').toString()),
        Text('Rating: ${m['vote_average']} • ${m['release_date'] ?? m['first_air_date'] ?? ''}'),
        if (movieSource != null) Padding(padding: const EdgeInsets.only(top: 12), child: FilledButton.icon(
          onPressed: () {
            Navigator.pop(ctx);
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: movieSource, queue: [movieSource], onDemand: true)));
          },
          icon: const Icon(Icons.play_arrow), label: const Text('PLAY FROM MY PLAYLIST'),
        )),
        if (!widget.tv && movieSource == null) const Padding(padding: EdgeInsets.only(top: 8), child: Text('No matching movie stream found in your playlists. Add an authorized M3U VOD source to enable playback.')),
        const SizedBox(height: 12),
        FutureBuilder<Map<String, dynamic>>(future: detailFuture, builder: (_, snap) {
          if (snap.hasError) return const Text('Details unavailable');
          if (!snap.hasData) return const LinearProgressIndicator();
          final d = snap.data!;
          final seasons = d['seasons'];
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (seasons is List) ...seasons.whereType<Map<String, dynamic>>().map((season) => ExpansionTile(
              title: Text('${season['name']} (${season['episode_count']} episodes)'),
              children: [TextButton(onPressed: () => episodes(id, season['season_number'], title(m)), child: const Text('View episodes'))],
            )),
          ]);
        }),
        const SizedBox(height: 12), const Text('Where to watch in Morocco (JustWatch)'),
        FutureBuilder<Map<String, dynamic>>(future: providerFuture, builder: (_, snap) {
          if (snap.hasError) return const Text('Providers unavailable');
          if (!snap.hasData) return const LinearProgressIndicator();
          final region = (snap.data!['results'] as Map?)?['MA'];
          if (region is! Map) return const Text('No provider listed for Morocco.');
          final free = ['free', 'ads'].any((type) => region[type] is List && (region[type] as List).isNotEmpty);
          final paid = ['flatrate', 'rent', 'buy'].any((type) => region[type] is List && (region[type] as List).isNotEmpty);
          final link = region['link'];
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final type in ['free', 'ads', 'flatrate', 'rent', 'buy'])
              if (region[type] is List && (region[type] as List).isNotEmpty)
                Text('${{'free': 'Free', 'ads': 'Free with ads', 'flatrate': 'Subscription', 'rent': 'Rent', 'buy': 'Buy'}[type]}: ${(region[type] as List).map((p) => p['provider_name']).join(', ')}'),
            if (free && link is String) FilledButton.icon(onPressed: () => openExternal(link), icon: const Icon(Icons.open_in_new), label: const Text('WATCH FREE – options')),
            if (!free) const Text('No free offer listed in Morocco.'),
            if (paid && link is String) OutlinedButton(onPressed: () => openExternal(link), child: const Text('Paid viewing options')),
          ]);
        }),
        FutureBuilder<Map<String, dynamic>>(future: trailerFuture, builder: (_, snap) {
          final rows = snap.data?['results'];
          if (rows is! List) return const SizedBox.shrink();
          final trailers = rows.whereType<Map<String, dynamic>>().where((v) => v['site'] == 'YouTube' && v['type'] == 'Trailer' && v['official'] == true && v['key'] is String).toList();
          if (trailers.isEmpty) return const SizedBox.shrink();
          final key = trailers.first['key'] as String;
          return OutlinedButton.icon(onPressed: () => openExternal(Uri.https('www.youtube.com', '/watch', {'v': key}).toString()), icon: const Icon(Icons.play_arrow), label: const Text('TRAILER'));
        }),
        const Text('Availability from JustWatch. Opens viewing options in your browser, not a direct video. Offers may change.'),
      ]))), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }
  Future<void> openExternal(String link) async {
    final uri = Uri.tryParse(link);
    bool opened = false;
    if (uri != null && uri.scheme == 'https' && ['www.themoviedb.org', 'themoviedb.org', 'www.youtube.com'].contains(uri.host)) {
      try { opened = await launchUrl(uri, mode: LaunchMode.externalApplication); } catch (_) {}
    }
    if (!opened && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open browser.')));
  }
  void episodes(int id, dynamic season, String seriesTitle) {
    final seasonNumber = season is num ? season.toInt() : int.tryParse('$season') ?? 0;
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(title: Text('Season $seasonNumber'),
      content: SizedBox(width: 480, child: FutureBuilder<Map<String, dynamic>>(future: getData('tv/$id/season/$seasonNumber'), builder: (_, snap) {
        if (snap.hasError) return const Text('Episodes unavailable');
        if (!snap.hasData) return const LinearProgressIndicator();
        final rows = snap.data!['episodes'] as List? ?? [];
        if (rows.isEmpty) return const Text('No episodes listed for this season.');
        return SingleChildScrollView(child: Column(children: rows.map((raw) {
          final episode = raw as Map<String, dynamic>;
          final number = (episode['episode_number'] as num?)?.toInt() ?? 0;
          final source = findEpisodeSource(seriesTitle, seasonNumber, number);
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('$number. ${episode['name'] ?? 'Episode'}'),
            subtitle: Text(source != null ? 'Matching playlist stream found' : 'No matching stream in your playlists'),
            trailing: Icon(source != null ? Icons.play_circle_fill : Icons.info_outline, color: source != null ? blue : Colors.white38),
            onTap: source == null ? null : () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: source, queue: [source], onDemand: true)));
            },
          );
        }).toList()));
      })), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))]));
  }
  @override
  Widget build(BuildContext context) {
    if (widget.apiKey.isEmpty) return const Center(child: Text('Enter your TMDB API key above.'));
    return Column(children: [
      const Text('This product uses the TMDB API but is not endorsed or certified by TMDB.', textAlign: TextAlign.center, style: TextStyle(fontSize: 10)),
      if (widget.query.trim().isEmpty) FilterChip(label: const Text('Free in Morocco'), selected: freeOnly, onSelected: (v) { freeOnly = v; load(); }),
      if (widget.query.trim().isEmpty) SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        ChoiceChip(label: const Text('All'), selected: genre == 0, onSelected: (_) { genre = 0; load(); }),
        ...genres.map((g) => ChoiceChip(label: Text('${g['name']}'), selected: genre == g['id'], onSelected: (_) { genre = g['id'] as int; load(); })),
      ])),
      if (widget.query.trim().isNotEmpty && freeOnly) const Text('Search shows all titles; check free offers in details.'),
      if (busy) const LinearProgressIndicator(),
      if (error != null) TextButton(onPressed: () => load(), child: Text('$error Retry')),
      Expanded(child: GridView.builder(padding: const EdgeInsets.all(12), gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: widget.mobile ? 2 : 4, mainAxisExtent: 245, crossAxisSpacing: 12, mainAxisSpacing: 12), itemCount: items.length, itemBuilder: (_, i) {
        final m = items[i]; final poster = m['poster_path'];
        return Material(color: panel, borderRadius: BorderRadius.circular(12), clipBehavior: Clip.antiAlias, child: InkWell(onTap: () => details(m), child: Column(children: [
          Expanded(child: SizedBox(width: double.infinity, child: poster is String ? Image.network('https://image.tmdb.org/t/p/w500$poster', fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.movie)) : const Icon(Icons.movie))),
          Padding(padding: const EdgeInsets.all(8), child: Text(title(m), maxLines: 2, overflow: TextOverflow.ellipsis)),
          const Text('Details / Where to watch', style: TextStyle(color: blue, fontSize: 11)),
        ])));
      })),
      if (!busy && error == null && items.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No titles found. Try another filter or Open films / series.')),
      if (!busy && page < total && page < 500) TextButton(onPressed: () => load(more: true), child: const Text('Load more')),
    ]);
  }
}

class WebSourcePage extends StatefulWidget {
  final String title, url;
  const WebSourcePage({super.key, required this.title, required this.url});
  @override
  State<WebSourcePage> createState() => _WebSourcePageState();
}
class _WebSourcePageState extends State<WebSourcePage> {
  late final WebViewController web;
  int progress = 0;
  @override
  void initState() {
    super.initState();
    web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(onProgress: (p) { if (mounted) setState(() => progress = p); }, onNavigationRequest: (r) { final u = Uri.tryParse(r.url); return u?.scheme == 'https' ? NavigationDecision.navigate : NavigationDecision.prevent; }))
      ..loadRequest(Uri.parse(widget.url));
  }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(widget.title), actions: [IconButton(tooltip: 'Web back', onPressed: () async { if (await web.canGoBack()) await web.goBack(); }, icon: const Icon(Icons.arrow_back)), IconButton(tooltip: 'Refresh', onPressed: () => web.reload(), icon: const Icon(Icons.refresh)), IconButton(tooltip: 'Open browser', onPressed: () => launchUrl(Uri.parse(widget.url), mode: LaunchMode.externalApplication), icon: const Icon(Icons.open_in_new))]), body: Column(children: [if (progress < 100) LinearProgressIndicator(value: progress / 100), Expanded(child: WebViewWidget(controller: web))]));
}
).hasMatch(entered);
    final playlistUrl = isCode
        ? 'https://fgcode.org/$entered'
        : (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty ? entered : null);
    if (playlistUrl == null) {
      showMessage('Enter an FG Code (letters/numbers) or a valid HTTPS M3U URL.'); return;
    }
    searchController.clear();
    setState(() { customPlaylist = playlistUrl; liveCategory = 'My playlist'; selected = 1; search = ''; });
    loadChannels();
    refreshVod();
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setString('customPlaylist', playlistUrl);
    } catch (_) { if (mounted) showMessage('Playlist could not be saved.'); }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _epgRefreshTimer?.cancel();
    _epgReloadTimer?.cancel();
    _epgRequest++;
    searchController.dispose();
    super.dispose();
  }

  bool loadingChannels = false;
  String? channelError;
  List<IPTVChannel> liveChannels = [];

  static const Map<String, String> playlists = {
    'Algeria': 'https://iptv-org.github.io/iptv/countries/dz.m3u',
    'Tunisia': 'https://iptv-org.github.io/iptv/countries/tn.m3u',
    'Egypt': 'https://iptv-org.github.io/iptv/countries/eg.m3u',
    'Spain': 'https://iptv-org.github.io/iptv/countries/es.m3u',
    'UK': 'https://iptv-org.github.io/iptv/countries/uk.m3u',
    'Morocco': 'https://iptv-org.github.io/iptv/countries/ma.m3u',
    'France': 'https://iptv-org.github.io/iptv/countries/fr.m3u',
    'News': 'https://iptv-org.github.io/iptv/categories/news.m3u',
    'Kids': 'https://iptv-org.github.io/iptv/categories/kids.m3u',
    'Music': 'https://iptv-org.github.io/iptv/categories/music.m3u',
    'Sports': 'https://iptv-org.github.io/iptv/categories/sports.m3u',
    'French': 'https://iptv-org.github.io/iptv/languages/fra.m3u',
    'Arabic': 'https://iptv-org.github.io/iptv/languages/ara.m3u',
    'International': 'https://iptv-org.github.io/iptv/index.m3u',
  };

  @override
  void initState() {
    super.initState();
    restorePreferences();
    loadChannels();
    _epgRefreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && selected == 1 && epgGuide != null) setState(() {});
    });
    _epgReloadTimer = Timer.periodic(const Duration(hours: 6), (_) {
      if (mounted && epgSourceUrl.isNotEmpty && !loadingEpg) loadEpg();
    });
    _refreshTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      if (mounted && selected == 1 && !loadingChannels) loadChannels();
    });
  }

  Future<List<dynamic>> apiList(String name) async {
    final response = await http.get(Uri.parse('https://iptv-org.github.io/api/$name.json')).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw Exception('API unavailable');
    return jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
  }

  Future<void> loadChannels() async {
    final request = ++_loadRequest;
    final category = liveCategory;
    final source = sources[category]!;
    final cacheKey = 'playlist46:$source';
    setState(() { loadingChannels = true; channelError = null; liveChannels = []; });
    String? cached;
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      cached = prefs.getString(cacheKey);
    } catch (_) {}
    if (!mounted || request != _loadRequest) return;
    if (cached != null) {
      final items = parseM3U(cached);
      if (items.isNotEmpty) setState(() { liveChannels = items; loadingChannels = false; });
    }
    try {
      final response = await http.get(Uri.parse(source)).timeout(const Duration(seconds: 45));
      if (response.statusCode != 200) throw Exception('Playlist unavailable');
      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      var parsed = parseM3U(body);
      if (parsed.isEmpty) throw Exception('Empty playlist');
      try { await prefs?.setString(cacheKey, body); } catch (_) {}
      if (!mounted || request != _loadRequest) return;
      setState(() { liveChannels = parsed; loadingChannels = false; });
      if (!playlists.containsKey(category)) return;
      try {
        final data = await Future.wait([apiList('streams'), apiList('logos')]);
        final streams = <String, List<Map<String, dynamic>>>{};
        final logos = <String, String>{};
        for (final row in data[0].whereType<Map<String, dynamic>>()) {
          final id = row['channel'];
          if (id is String) streams.putIfAbsent(id, () => []).add(row);
        }
        for (final row in data[1].whereType<Map<String, dynamic>>()) {
          final id = row['channel']; final url = row['url'];
          if (id is String && url is String && url.startsWith('https://')) logos.putIfAbsent(id, () => url);
        }
        final allowedById = <String, Set<String>>{};
        final feedsById = <String, List<IPTVChannel>>{};
        for (final p in parsed) {
          if (p.channelId.isNotEmpty) {
            allowedById.putIfAbsent(p.channelId, () => <String>{}).add(p.url);
            feedsById.putIfAbsent(p.channelId, () => []).add(p);
          }
        }
        parsed = parsed.map((c) {
          final rows = streams[c.channelId] ?? [];
          final matches = rows.where((r) => r['url'] == c.url);
          final primary = matches.isEmpty ? null : matches.first;
          Map<String, String> headersFor(Map<String, dynamic> r) => {
            if (r['user_agent'] is String && (r['user_agent'] as String).isNotEmpty) 'User-Agent': r['user_agent'] as String,
            if (r['referrer'] is String && (r['referrer'] as String).isNotEmpty) 'Referer': r['referrer'] as String,
          };
          final alternatives = <IPTVChannel>[];
          // Only use alternative feeds already present in the selected playlist.
          final allowed = allowedById[c.channelId] ?? <String>{};
          for (final r in rows) {
            final url = r['url'];
            if (url is String && url != c.url && url.startsWith('https://') && allowed.contains(url)) {
              alternatives.add(IPTVChannel(name: c.name, group: c.group, url: url, headers: headersFor(r)));
              if (alternatives.length == 4) break;
            }
          }
          for (final other in (feedsById[c.channelId] ?? <IPTVChannel>[]).where((p) => p.url != c.url)) {
            if (alternatives.length >= 4) break;
            if (!alternatives.any((a) => a.url == other.url)) alternatives.add(other);
          }
          return IPTVChannel(name: c.name, group: c.group, url: c.url, channelId: c.channelId,
            logo: logos[c.channelId] ?? c.logo, headers: {...c.headers, if (primary != null) ...headersFor(primary)}, alternatives: alternatives);
        }).toList();
        if (!mounted || request != _loadRequest) return;
        setState(() => liveChannels = parsed);
      } catch (_) { /* M3U remains usable if metadata is unavailable. */ }
    } catch (_) {
      if (!mounted || request != _loadRequest) return;
      setState(() { loadingChannels = false; if (liveChannels.isEmpty) channelError = 'Could not load channels. Check your internet and try again.'; });
    }
  }

  List<IPTVChannel> parseM3U(String content) {
    final result = <String, IPTVChannel>{};
    String? name, logo;
    String group = 'Live TV', id = '';
    var headers = <String, String>{};
    for (final raw in content.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.startsWith('#EXTINF')) {
        final comma = line.lastIndexOf(',');
        name = comma >= 0 ? line.substring(comma + 1).trim() : 'Unknown channel';
        group = RegExp(r'group-title="([^"]*)"').firstMatch(line)?.group(1) ?? 'Live TV';
        logo = RegExp(r'tvg-logo="([^"]*)"').firstMatch(line)?.group(1);
        id = RegExp(r'tvg-id="([^"]*)"').firstMatch(line)?.group(1) ?? '';
        headers = {};
      } else if (line.startsWith('#EXTVLCOPT:http-user-agent=')) {
        headers['User-Agent'] = line.substring('#EXTVLCOPT:http-user-agent='.length);
      } else if (line.startsWith('#EXTVLCOPT:http-referrer=')) {
        headers['Referer'] = line.substring('#EXTVLCOPT:http-referrer='.length);
      } else if (name != null && line.isNotEmpty && !line.startsWith('#')) {
        if (line.startsWith('https://') || line.startsWith('http://')) {
          result[line] = IPTVChannel(name: name, group: group, url: line, logo: logo, channelId: id, headers: Map.of(headers));
        }
        name = null;
      }
    }
    return result.values.toList();
  }

  final menus = [
    'Home',
    'Live TV',
    'Movies',
    'Series',
    'Favorites',
    'Settings',
  ];

  final icons = [
    Icons.home_rounded,
    Icons.live_tv_rounded,
    Icons.movie_rounded,
    Icons.video_library_rounded,
    Icons.favorite_rounded,
    Icons.settings_rounded,
  ];

  static const openMovies = [
    IPTVChannel(name: 'Big Buck Bunny', group: 'Comedy', url: 'https://upload.wikimedia.org/wikipedia/commons/transcoded/c/c0/Big_Buck_Bunny_4K.webm/Big_Buck_Bunny_4K.webm.720p.vp9.webm', logo: 'https://upload.wikimedia.org/wikipedia/commons/thumb/c/c0/Big_Buck_Bunny_4K.webm/640px--Big_Buck_Bunny_4K.webm.jpg'),
    IPTVChannel(name: 'Sintel', group: 'Fantasy', url: 'https://upload.wikimedia.org/wikipedia/commons/transcoded/f/f1/Sintel_movie_4K.webm/Sintel_movie_4K.webm.720p.vp9.webm', logo: 'https://upload.wikimedia.org/wikipedia/commons/thumb/f/f1/Sintel_movie_4K.webm/640px--Sintel_movie_4K.webm.jpg'),
    IPTVChannel(name: 'Tears of Steel', group: 'Sci-Fi', url: 'https://download.blender.org/demo/movies/ToS/tears_of_steel_720p.mov'),
    IPTVChannel(name: 'Elephants Dream', group: 'Animation', url: 'https://download.blender.org/ED/elephantsdream-720-h264-st-aac.mov'),
    IPTVChannel(name: 'Spring', group: 'Fantasy', url: 'https://upload.wikimedia.org/wikipedia/commons/transcoded/a/a5/Spring_-_Blender_Open_Movie.webm/Spring_-_Blender_Open_Movie.webm.720p.vp9.webm', logo: 'https://upload.wikimedia.org/wikipedia/commons/thumb/a/a5/Spring_-_Blender_Open_Movie.webm/640px--Spring_-_Blender_Open_Movie.webm.jpg'),
  ];
  static const movieDescriptions = [
    'A rabbit defends his peaceful forest.',
    'A traveler searches for her dragon.',
    'A futuristic robotic threat.',
    'A surreal mechanical world.',
    'A shepherd girl encounters ancient spirits.',
  ];
  static const movieLicenses = [
    '3.0',
    '3.0',
    '3.0',
    '2.5',
    '4.0',
  ];
  String movieGenre = 'All';

  static const seriesPoster = 'https://morevnaproject.org/wp-content/uploads/2022/05/2015-12-29_landscape-cover-for-the-website-1024x639.png';
  static const episodeTitles = <int, String>{
    3: 'The Secret Ingredients', 4: 'Stroke of Genius',
    5: 'Special holiday episode', 6: 'The Potion Contest',
  };
  static const playableEpisode = IPTVChannel(
    name: 'Pepper & Carrot - Episode 6: The Potion Contest',
    group: 'Series / Animation',
    url: 'https://upload.wikimedia.org/wikipedia/commons/7/79/Morevna_Project_-_Pepper%26Carrot_%28animated_comic%29_-_Episode_6_-_The_Potion_Contest.webm', logo: seriesPoster,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = constraints.maxWidth < 650;

        return Scaffold(
          body: FocusTraversalGroup(
            policy: ReadingOrderTraversalPolicy(),
            child: SafeArea(
            child: Row(
              children: [
                if (!mobile) sidebar(),
                Expanded(
                  child: Column(
                    children: [
                      topBar(mobile),
                      Expanded(child: page(mobile)),
                    ],
                  ),
                ),
              ],
            ),
            ),
          ),
          bottomNavigationBar: mobile ? bottomBar() : null,
        );
      },
    );
  }

  Widget sidebar() {
    return Container(
      width: 205,
      color: const Color(0xFF0C1528),
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 25,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '▶ TV PREMIUM',
            style: TextStyle(
              color: blue,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 40),
          ...List.generate(menus.length, (i) {
            return menuItem(i);
          }),
          const Spacer(),
          const Text(
            'PREMIUM EXPERIENCE',
            style: TextStyle(color: Colors.white38, fontSize: 10),
          ),
          const SizedBox(height: 8),
          const Text(
            'Version 6.0',
            style: TextStyle(color: Colors.white54),
          ),
        ],
      ),
    );
  }

  Widget menuItem(int i) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Focus(
        onFocusChange: (value) {
          // Focus alone does not change pages.
        },
        child: InkWell(
          autofocus: i == 0,
          onTap: () => navigate(i),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            decoration: BoxDecoration(
              color: selected == i
                  ? blue.withValues(alpha: 0.85)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(icons[i], size: 21),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    menus[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget bottomBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0C1528),
        border: Border(top: BorderSide(color: Colors.white10)),
      ),
      child: NavigationBar(
        backgroundColor: const Color(0xFF0C1528),
        indicatorColor: blue.withValues(alpha: 0.25),
        selectedIndex: selected,
        onDestinationSelected: navigate,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.live_tv_outlined),
            label: 'Live',
          ),
          NavigationDestination(
            icon: Icon(Icons.movie_outlined),
            label: 'Movies',
          ),
          NavigationDestination(
            icon: Icon(Icons.video_library_outlined),
            label: 'Series',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_outline),
            label: 'Favorites',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget topBar(bool mobile) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: mobile ? 16 : 28,
        vertical: 16,
      ),
      child: Row(
        children: [
          if (mobile)
            const Icon(Icons.play_circle_fill, color: blue, size: 28),
          if (mobile) const SizedBox(width: 8),
          Expanded(
            child: Text(
              mobile ? 'TV PREMIUM' : menus[selected],
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          SizedBox(
            width: mobile ? 125 : 220,
            height: 42,
            child: TextField(
              controller: searchController,
              onChanged: (value) {
                setState(() => search = value);
              },
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search...',
                prefixIcon: const Icon(Icons.search, size: 18),
                filled: true,
                fillColor: panel,
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget page(bool mobile) {
    switch (selected) {
      case 1:
        return liveTvPage(mobile);
      case 2:
        return catalogPage(mobile, false);
      case 3:
        return catalogPage(mobile, true);
      case 4:
        return favoritesPage(mobile);
      case 5:
        return settingsPage(mobile);
      default:
        return homePage(mobile);
    }
  }

  Widget homePage(bool mobile) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            height: mobile ? 190 : 230,
            padding: EdgeInsets.all(mobile ? 20 : 30),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF1456A4),
                  Color(0xFF101B38),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'WELCOME TO',
                  style: TextStyle(
                    color: Color(0xFF80C5FF),
                    letterSpacing: 2,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'TV PREMIUM',
                  style: TextStyle(
                    fontSize: mobile ? 27 : 36,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Entertainment Without Limits.',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          const Text(
            'EXPLORE CATEGORIES',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: mobile ? 2 : 3,
            childAspectRatio: mobile ? 1.5 : 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            children: [
              categoryCard('Live TV', Icons.live_tv, 1),
              categoryCard('Movies', Icons.movie, 2),
              categoryCard('Series', Icons.video_library, 3),
              categoryCard('Favorites', Icons.favorite, 4),
              categoryCard('Settings', Icons.settings, 5),
              categoryCard('Home', Icons.home, 0),
            ],
          ),
          const SizedBox(height: 25),
          const Text(
            'YOUR ENTERTAINMENT HUB',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text(
            'Connect your authorized playlist to start watching.',
            style: TextStyle(color: Colors.white54),
          ),
        ],
      ),
    );
  }

  Widget categoryCard(String title, IconData icon, int target) {
    return InkWell(
      onTap: () {
        navigate(target);
      },
      borderRadius: BorderRadius.circular(15),
      child: Container(
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: blue, size: 27),
            const SizedBox(height: 9),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget liveTvPage(bool mobile) {
    final query = search.trim().toLowerCase();
    final available = liveChannels.where((channel) => playlists.containsKey(liveCategory) || mediaKind(channel) == 0).toList();
    final groups = available.map((channel) => channel.group.trim()).where((group) => group.isNotEmpty).toSet().toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final filtered = available.where((channel) =>
        (!favoritesOnly || savedChannels.containsKey(channel.url)) &&
        (liveGroup == 'All' || channel.group.trim() == liveGroup) &&
        (channel.name.toLowerCase().contains(query) || channel.group.toLowerCase().contains(query))).toList();
    return Padding(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          pageTitle('Live TV'),
          const SizedBox(height: 12),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(

            children: sources.keys.map((category) => ChoiceChip(
              label: Text(category),
              selected: liveCategory == category,
              onSelected: (value) {
                if (!value || liveCategory == category) return;
                setState(() { liveCategory = category; liveGroup = 'All'; });
                loadChannels();
              },
            )).toList(),
          )),
          if (groups.isNotEmpty) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
              ChoiceChip(label: const Text('All'), selected: liveGroup == 'All', onSelected: (_) => setState(() => liveGroup = 'All')),
              const SizedBox(width: 6),
              ...groups.map((group) => Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(
                label: Text(group, maxLines: 1, overflow: TextOverflow.ellipsis),
                selected: liveGroup == group,
                onSelected: (_) => setState(() => liveGroup = group),
              ))),
            ])),
          ],
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('${filtered.length} channels · ${liveGroup == 'All' ? 'All groups' : liveGroup}')),
            FilterChip(
              avatar: Icon(favoritesOnly ? Icons.favorite : Icons.favorite_border, size: 16),
              label: const Text('Favorites'),
              selected: favoritesOnly,
              onSelected: (value) => setState(() => favoritesOnly = value),
            ),
            const SizedBox(width: 8),
            IconButton(onPressed: loadingChannels ? null : loadChannels,
                tooltip: 'Refresh channels', icon: const Icon(Icons.refresh)),
          ]),
          Expanded(child: loadingChannels
              ? const Center(child: CircularProgressIndicator())
              : channelError != null
                  ? Center(child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(channelError!, textAlign: TextAlign.center),
                        ElevatedButton(onPressed: loadChannels, child: const Text('Retry')),
                      ],
                    ))
                  : filtered.isEmpty ? emptyState('No channels found')
                  : GridView.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: mobile ? 1 : 2,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        mainAxisExtent: 112,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (context, i) => liveChannelCard(filtered[i], queue: filtered),
                    )),
        ],
      ),
    );
  }

  Widget liveChannelCard(IPTVChannel channel, {List<IPTVChannel>? queue}) {
    return Material(
      color: panel,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ChannelPlayerPage(channel: channel, queue: queue, onDemand: mediaKind(channel) != 0),
        )),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            SizedBox(width: 45, height: 45,
              child: channel.logo != null && channel.logo!.isNotEmpty
                  ? Image.network(channel.logo!, fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(Icons.live_tv, color: blue))
                  : const Icon(Icons.live_tv, color: blue)),
            const SizedBox(width: 12),
            Expanded(child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(channel.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(channel.group, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54, fontSize: 12)),
                if (epgGuide?.nowPlaying(channel.channelId, DateTime.now().toUtc()) case final current?)
                  Text('NOW: ${current.title}', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.lightBlueAccent, fontSize: 11)),
                if (epgGuide?.nextProgramme(channel.channelId, DateTime.now().toUtc()) case final next?)
                  Text('NEXT: ${next.title}', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white38, fontSize: 10)),
              ],
            )),
            IconButton(tooltip: 'Favorite', onPressed: () => toggleChannel(channel),
              icon: Icon(savedChannels.containsKey(channel.url) ? Icons.favorite : Icons.favorite_border,
                color: savedChannels.containsKey(channel.url) ? Colors.redAccent : Colors.white54)),
            const Icon(Icons.play_circle_outline, color: blue),
          ]),
        ),
      ),
    );
  }

  Future<void> configureTmdb() async {
    String value = tmdbKey;
    final key = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('TMDB API key'),
      content: TextFormField(initialValue: value, obscureText: true, onChanged: (v) => value = v,
        decoration: const InputDecoration(labelText: 'API key (v3)')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, value.trim()), child: const Text('Save'))],
    ));
    if (!mounted || key == null) return;
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString('tmdbKey', key);
    if (!mounted) return;
    if (!saved) { showMessage('Could not save TMDB key.'); return; }
    setState(() { tmdbKey = key; openOnly = key.isEmpty; });
  }

  Widget catalogPage(bool mobile, bool tv) {
    return Column(children: [
      Wrap(children: [
        ChoiceChip(label: const Text('My playlists'), selected: playlistMode, onSelected: (_) => setState(() => playlistMode = true)),
        ChoiceChip(label: const Text('Open / TMDB'), selected: !playlistMode, onSelected: (_) => setState(() => playlistMode = false)),
        TextButton(onPressed: () => openWebSources(), child: const Text('Web sources')),
      ]),
      Expanded(child: playlistMode ? vodPage(mobile, tv) : originalCatalogPage(mobile, tv)),
    ]);
  }

  Widget originalCatalogPage(bool mobile, bool tv) {
    if (openOnly || tmdbKey.isEmpty) {
      return Column(children: [
      Wrap(alignment: WrapAlignment.center, children: [
        TextButton(onPressed: configureTmdb, child: const Text('TMDB key')),
        TextButton(onPressed: tmdbKey.isEmpty ? null : () => setState(() => openOnly = false), child: const Text('TMDB catalogue')),
        TextButton(onPressed: () => launchUrl(Uri.https('watch.plex.tv', tv ? '/tv' : '/movies'), mode: LaunchMode.externalApplication), child: const Text('Plex – free options')),
      ]),
      Expanded(child: tv ? seriesPage(mobile) : moviesPage(mobile)),
      ]);
    }
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        TextButton(onPressed: configureTmdb, child: const Text('TMDB key')),
        TextButton(onPressed: () => setState(() => openOnly = true), child: const Text('Open films / series')),
      ]),
      Expanded(child: TmdbCatalog(key: ValueKey('${tv}_$tmdbKey'), apiKey: tmdbKey, tv: tv, query: search, mobile: mobile, playlistItems: vodSources.values.expand((items) => items).toList())),
    ]);
  }

  Widget moviesPage(bool mobile) {
    final query = search.trim().toLowerCase();
    final items = openMovies.where((c) =>
      (movieGenre == 'All' || c.group == movieGenre) &&
      (c.name.toLowerCase().contains(query) || c.group.toLowerCase().contains(query))).toList();
    return Padding(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: pageTitle('Movies')), IconButton(tooltip: 'Reset filters', onPressed: () { searchController.clear(); setState(() { search = ''; movieGenre = 'All'; }); }, icon: const Icon(Icons.refresh))]),
        const Text('Open films by Blender Foundation', style: TextStyle(color: Colors.white54)),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children:
          ['All', 'Animation', 'Comedy', 'Fantasy', 'Sci-Fi'].map((g) => Padding(
            padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(g),
              selected: movieGenre == g, onSelected: (_) => setState(() => movieGenre = g)))).toList())),
        const SizedBox(height: 12),
        Expanded(child: items.isEmpty ? emptyState('No movies found') : GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: mobile ? 2 : 4,
            crossAxisSpacing: 12, mainAxisSpacing: 12, mainAxisExtent: 220),
          itemCount: items.length, itemBuilder: (_, i) {
            final c = items[i];
            return Material(color: panel, borderRadius: BorderRadius.circular(15), clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: () => showMovie(c), child: Column(children: [
                Expanded(child: SizedBox(width: double.infinity, child: movieArtwork(c))),
                Padding(padding: const EdgeInsets.all(8), child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(tooltip: 'Play', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: c, queue: openMovies, onDemand: true))), icon: const Icon(Icons.play_circle, color: blue)),
                  IconButton(tooltip: 'Favorite', onPressed: () => toggleChannel(c), icon: Icon(savedChannels.containsKey(c.url) ? Icons.favorite : Icons.favorite_border, color: Colors.redAccent)),
                ]),
              ])));
          })),
      ]),
    );
  }

  Widget movieArtwork(IPTVChannel c) {
    final fallback = Container(
      decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF1456A4), panel], begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: Center(child: Padding(padding: const EdgeInsets.all(12), child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.movie, size: 36, color: Colors.white70),
        const SizedBox(height: 8),
        Text(c.name, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
      ]))),
    );
    return c.logo == null ? fallback : Image.network(c.logo!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback);
  }

  void showMovie(IPTVChannel c) {
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text(c.name),
      content: Text('${movieDescriptions[openMovies.indexOf(c)]}\n\nBlender Foundation / Blender Institute. Creative Commons Attribution ${movieLicenses[openMovies.indexOf(c)]}. Source: https://studio.blender.org/films/\nLicense: https://creativecommons.org/licenses/by/${movieLicenses[openMovies.indexOf(c)]}/'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        FilledButton.icon(onPressed: () { Navigator.pop(ctx); Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: c, queue: openMovies, onDemand: true))); }, icon: const Icon(Icons.play_arrow), label: const Text('Play'))],
    ));
  }

  Widget seriesPage(bool mobile) {
    final query = search.trim().toLowerCase();
    final matches = 'pepper & carrot animation fantasy'.contains(query) ||
        episodeTitles.values.any((t) => t.toLowerCase().contains(query));
    return Padding(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: pageTitle('Series')), IconButton(tooltip: 'Reset filters', onPressed: () { searchController.clear(); setState(() => search = ''); }, icon: const Icon(Icons.refresh))]), const SizedBox(height: 12),
        Expanded(child: !matches ? emptyState('No series found') : ListView(children: [
          Material(color: panel, borderRadius: BorderRadius.circular(15),
            clipBehavior: Clip.antiAlias, child: InkWell(onTap: showSeries,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(height: 180, width: double.infinity, child: Image.network(seriesPoster,
                  fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.video_library, size: 64, color: blue))),
                const Padding(padding: EdgeInsets.all(12), child: Text('Pepper & Carrot', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
                const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('Animation / Fantasy • 4 released episodes')),
                const Padding(padding: EdgeInsets.all(12), child: Text('View episodes', style: TextStyle(color: blue))),
              ]))),
        ])),
      ]),
    );
  }

  void showSeries() {
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Pepper & Carrot'),
      content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('A young witch and her cat explore a magical world.'),
          const SizedBox(height: 12),
          const Text('Released episodes', style: TextStyle(fontWeight: FontWeight.bold)),
          ...episodeTitles.entries.map((e) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Episode ${e.key}: ${e.value}'),
            subtitle: Text(e.key == 6 ? 'In-app player' : 'Official source page'),
            trailing: Icon(e.key == 6 ? Icons.play_circle : Icons.info_outline, color: blue),
            onTap: () {
              if (e.key == 6) {
                Navigator.pop(ctx);
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: playableEpisode, onDemand: true)));
              } else {
                showDialog<void>(context: ctx, builder: (info) => AlertDialog(
                  title: Text(e.value),
                  content: SelectableText('Direct video not verified. Copy this official page into your browser:\nhttps://morevnaproject.org/pepper-and-carrot/episode-${e.key}/'),
                  actions: [TextButton(onPressed: () => Navigator.pop(info), child: const Text('Close'))],
                ));
              }
            },
          )),
          const SizedBox(height: 8),
          const SelectableText('Credits: Morevna Project, David Revoy, Nikolai Mamashev and Gregoire Lourme. Episode 6: CC BY-SA 4.0. Source: Wikimedia Commons / Morevna Project. https://creativecommons.org/licenses/by-sa/4.0/'),
        ],
      ))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        TextButton.icon(onPressed: () { toggleChannel(playableEpisode); Navigator.pop(ctx); }, icon: const Icon(Icons.favorite_border), label: const Text('Toggle episode 6 favorite'))],
    ));
  }

  Widget favoritesPage(bool mobile) {
    final filtered = savedChannels.values.where((c) =>
      c.name.toLowerCase().contains(search.toLowerCase())).toList();
    return Padding(padding: EdgeInsets.all(mobile ? 16 : 28), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        pageTitle('Favorites'), const SizedBox(height: 18),
        Expanded(child: filtered.isEmpty ? emptyState('Your favorite channels, movies and episodes will appear here') :
          GridView.builder(gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: mobile ? 1 : 2, mainAxisExtent: 90,
            crossAxisSpacing: 14, mainAxisSpacing: 14), itemCount: filtered.length,
            itemBuilder: (_, i) => liveChannelCard(filtered[i], queue: filtered))),
      ],
    ));
  }

  Widget settingsPage(bool mobile) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          pageTitle('Settings'),
          ListTile(leading: const Icon(Icons.playlist_add), title: const Text('Manage M3U sources'), onTap: () => manageSources(false)),
          ListTile(leading: const Icon(Icons.language), title: const Text('Manage web sources'), onTap: () => manageSources(true)),
          ListTile(leading: const Icon(Icons.public), title: const Text('Open web sources'), onTap: openWebSources),
          ListTile(leading: const Icon(Icons.key), title: const Text('TMDB API key'), subtitle: Text(tmdbKey.isEmpty ? 'Not configured' : 'Configured on this device'), onTap: configureTmdb),
          ListTile(leading: const Icon(Icons.event_note), title: const Text('XMLTV / EPG guide'), subtitle: Text(epgSourceUrl.isEmpty ? 'Not configured' : loadingEpg ? 'Loading guide…' : '${epgGuide?.channels.length ?? 0} channels in guide'), onTap: configureEpg, trailing: IconButton(tooltip: 'Refresh EPG', onPressed: epgSourceUrl.isEmpty || loadingEpg ? null : loadEpg, icon: const Icon(Icons.refresh))),
          const SizedBox(height: 20),
          settingTile(
            Icons.playlist_play,
            'Playlist',
            customPlaylist == null ? 'Public playlists included' : 'Public + custom playlist',
          ),
          settingTile(
            Icons.language,
            'Language',
            'English',
          ),
          settingTile(
            Icons.high_quality,
            'Video quality',
            'Automatic',
          ),
          settingTile(
            Icons.info_outline,
            'About TV PREMIUM',
            'Version 6.0',
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: connectPlaylist,
            icon: const Icon(Icons.add),
            label: const Text('Connect playlist'),
            style: ElevatedButton.styleFrom(
              backgroundColor: blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 15,
              ),
            ),
          ),
        ],
      ),
    );
  }

  int mediaKind(IPTVChannel c) {
    final group = c.group.toLowerCase();
    final path = Uri.tryParse(c.url)?.path.toLowerCase() ?? '';
    if (RegExp(r'\b(series|séries|episodes|épisodes|tv shows)\b').hasMatch(group) || RegExp(r'\bs\d{1,2}e\d{1,3}\b', caseSensitive: false).hasMatch(c.name) || path.contains('/series/')) return 2;
    if (RegExp(r'\b(movies|films|vod|cinema|cinéma)\b').hasMatch(group) || path.contains('/movie/') || RegExp(r'\.(mp4|mkv|webm|mov)$').hasMatch(path)) return 1;
    return 0;
  }

  Future<void> refreshVod() async {
    final id = ++vodRequest;
    setState(() { refreshingVod = true; vodStatus = ''; });
    final all = {...extraPlaylists, if (customPlaylist != null) 'My playlist': customPlaylist!};
    final result = <String, List<IPTVChannel>>{};
    int failures = 0;
    await Future.wait(all.entries.map((e) async {
      try {
        final r = await http.get(Uri.parse(e.value)).timeout(const Duration(seconds: 35));
        if (r.statusCode != 200) throw Exception('HTTP error');
        final items = parseM3U(utf8.decode(r.bodyBytes, allowMalformed: true));
        if (items.isEmpty) throw Exception('Empty playlist');
        result[e.key] = items.where((c) => mediaKind(c) != 0).toList();
      } catch (_) { failures++; if (vodSources.containsKey(e.key)) result[e.key] = vodSources[e.key]!; }
    }));
    if (!mounted || id != vodRequest) return;
    setState(() { vodSources..clear()..addAll(result); refreshingVod = false; vodStatus = failures == 0 ? '' : '$failures source(s) unavailable'; });
  }

  Widget vodPage(bool mobile, bool tv) {
    final q = search.toLowerCase();
    final items = {for (final c in vodSources.values.expand((v) => v)) if (mediaKind(c) == (tv ? 2 : 1) && '${c.name} ${c.group}'.toLowerCase().contains(q)) c.url: c}.values.toList();
    return Column(children: [
      Wrap(children: [TextButton.icon(onPressed: () => manageSources(false), icon: const Icon(Icons.add), label: const Text('Add / manage M3U')), TextButton.icon(onPressed: refreshingVod ? null : refreshVod, icon: const Icon(Icons.refresh), label: const Text('Refresh')), Text('${items.length} titles')]),
      if (refreshingVod) const LinearProgressIndicator(),
      if (vodStatus.isNotEmpty) Text(vodStatus),
      Expanded(child: items.isEmpty ? Center(child: Text(refreshingVod ? 'Loading sources...' : 'Add an authorized VOD playlist or open Web sources.')) : GridView.builder(
        padding: const EdgeInsets.all(12), gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: mobile ? 2 : 4, mainAxisExtent: 210, crossAxisSpacing: 12, mainAxisSpacing: 12), itemCount: items.length,
        itemBuilder: (_, i) { final c = items[i]; return Card(child: InkWell(onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: c, queue: items, onDemand: true))), child: Column(children: [Expanded(child: SizedBox(width: double.infinity, child: movieArtwork(c))), Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis), IconButton(onPressed: () => toggleChannel(c), icon: Icon(savedChannels.containsKey(c.url) ? Icons.favorite : Icons.favorite_border))]))); },
      )),
    ]);
  }

  Future<void> manageSources(bool web) async {
    final map = web ? webSources : extraPlaylists;
    await showDialog<void>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
      title: Text(web ? 'Web sources' : 'M3U sources'),
      content: SizedBox(width: 500, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final e in map.entries.toList()) ListTile(title: Text(e.key), subtitle: Text(e.value, maxLines: 1, overflow: TextOverflow.ellipsis), onTap: () async { await editSource(web, e.key); if (ctx.mounted) update(() {}); }, trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () async { setState(() { map.remove(e.key); if (!web && liveCategory == e.key) liveCategory = 'International'; }); await saveSources(web); if (ctx.mounted) update(() {}); if (!web && mounted) { loadChannels(); refreshVod(); } })),
        TextButton.icon(onPressed: () async { await editSource(web, null); if (ctx.mounted) update(() {}); }, icon: const Icon(Icons.add), label: const Text('Add source')),
      ]))), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done'))],
    )));
  }

  Future<void> saveSources(bool web) async {
    try { final prefs = await SharedPreferences.getInstance(); await prefs.setString(web ? 'webSources' : 'extraPlaylists', jsonEncode(web ? webSources : extraPlaylists)); } catch (_) { if (mounted) showMessage('Could not save sources'); }
  }

  Future<void> editSource(bool web, String? old) async {
    final map = web ? webSources : extraPlaylists;
    String name = old ?? '', url = map[old] ?? '';
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Authorized source'), content: Column(mainAxisSize: MainAxisSize.min, children: [TextFormField(initialValue: name, decoration: const InputDecoration(labelText: 'Name'), onChanged: (v) => name = v), TextFormField(initialValue: url, decoration: const InputDecoration(labelText: 'HTTPS URL'), onChanged: (v) => url = v)]), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save'))]));
    if (!mounted || ok != true) return;
    name = name.trim(); url = url.trim(); final uri = Uri.tryParse(url);
    if (name.isEmpty || uri == null || uri.scheme != 'https' || uri.host.isEmpty || (!web && (playlists.containsKey(name) || name == 'My playlist'))) { showMessage('Invalid name or HTTPS URL'); return; }
    setState(() { if (old != null) map.remove(old); map[name] = url; if (!web && liveCategory == old) liveCategory = name; });
    await saveSources(web);
    if (!web && mounted) { loadChannels(); refreshVod(); }
  }

  void openWebSources() {
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(title: const Text('Web sources'), content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [for (final e in webSources.entries) ListTile(leading: const Icon(Icons.public), title: Text(e.key), onTap: () { Navigator.pop(ctx); Navigator.of(context).push(MaterialPageRoute(builder: (_) => WebSourcePage(title: e.key, url: e.value))); }), TextButton(onPressed: () { Navigator.pop(ctx); manageSources(true); }, child: const Text('Manage sources'))]))), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))]));
  }

  Widget settingTile(IconData icon, String title, String subtitle) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          Icon(icon, color: blue, size: 25),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.white54),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: Colors.white38),
        ],
      ),
    );
  }

  Widget pageTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 23,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget emptyState(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.video_library_outlined,
            size: 60,
            color: Colors.white24,
          ),
          const SizedBox(height: 14),
          Text(
            message,
            style: const TextStyle(color: Colors.white54),
          ),
        ],
      ),
    );
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF17345C),
      ),
    );
  }
}


class IPTVChannel {
  final String name;
  final String group;
  final String url;
  final String? logo;
  final String channelId;
  final Map<String, String> headers;
  final List<IPTVChannel> alternatives;

  const IPTVChannel({
    required this.name,
    required this.group,
    required this.url,
    this.logo,
    this.channelId = '',
    this.headers = const {},
    this.alternatives = const [],
  });
}

class ChannelPlayerPage extends StatefulWidget {
  final IPTVChannel channel;
  final List<IPTVChannel>? queue;
  final bool onDemand;
  const ChannelPlayerPage({super.key, required this.channel, this.queue, this.onDemand = false});
  @override
  State<ChannelPlayerPage> createState() => _ChannelPlayerPageState();
}

class _ChannelPlayerPageState extends State<ChannelPlayerPage> {
  VideoPlayerController? controller;
  String? error;
  int sourceIndex = 0;
  String playbackStatus = '';
  bool loading = true, full = false, advancingToNext = false;
  double volume = 1, previousVolume = 1;
  int request = 0;
  late final List<IPTVChannel> queue;
  late int index;
  IPTVChannel get current => queue[index];
  bool get vod => widget.onDemand || current.url.toLowerCase().endsWith('.mp4') || current.url.toLowerCase().endsWith('.webm') || current.url.toLowerCase().endsWith('.mov');
  @override
  void initState() {
    super.initState();
    queue = List.of(widget.queue ?? [widget.channel]);
    index = queue.indexWhere((c) => c.url == widget.channel.url);
    if (index < 0) { queue.add(widget.channel); index = queue.length - 1; }
    initializePlayer();
  }
  void handlePlaybackUpdate() {
    final active = controller;
    if (!mounted || !vod || advancingToNext || active == null || !active.value.isCompleted) return;
    if (index >= queue.length - 1) return;
    advancingToNext = true;
    change(1);
  }

  Future<void> initializePlayer() async {
    final id = ++request;
    final item = current;
    final old = controller;
    advancingToNext = false;
    old?.removeListener(handlePlaybackUpdate);
    setState(() { controller = null; loading = true; error = null; });
    await old?.dispose();
    final candidates = [item, ...item.alternatives];
    for (int attempt = 0; attempt < candidates.length; attempt++) {
      final candidate = candidates[(sourceIndex + attempt) % candidates.length];
      if (!mounted || id != request) return;
      setState(() => playbackStatus = 'Trying source ${attempt + 1}/${candidates.length}');
      VideoPlayerController? pending;
      try {
        final next = VideoPlayerController.networkUrl(Uri.parse(candidate.url), httpHeaders: candidate.headers);
        pending = next;
        await next.initialize().timeout(const Duration(seconds: 20));
        if (!mounted || id != request) { await next.dispose(); return; }
        await next.setVolume(volume);
        if (!mounted || id != request) { await next.dispose(); return; }
        setState(() { controller = next; loading = false; sourceIndex = (sourceIndex + attempt) % candidates.length; });
        next.addListener(handlePlaybackUpdate);
        await next.play();
        return;
      } catch (_) {
        try { await pending?.dispose(); } catch (_) {}
      }
    }
    if (!mounted || id != request) return;
    setState(() { loading = false; error = 'No available stream. Try another channel.'; });
  }
  void change(int delta) {
    if (queue.length < 2) return;
    index = (index + delta + queue.length) % queue.length;
    sourceIndex = 0;
    initializePlayer();
  }
  void setVolume(double v) {
    setState(() => volume = v);
    controller?.setVolume(v);
  }
  void toggleFull() {
    setState(() => full = !full);
    SystemChrome.setEnabledSystemUIMode(full ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }
  @override
  void dispose() {
    request++;
    controller?.removeListener(handlePlaybackUpdate);
    controller?.dispose();
    if (full) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }
  String formatPlaybackTime(Duration duration) {
    final totalSeconds = duration.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '${hours}:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final p = controller;
    return Scaffold(backgroundColor: Colors.black,
      appBar: full ? null : AppBar(title: Text(current.name, overflow: TextOverflow.ellipsis)),
      body: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.space): () {
            final active = controller;
            if (active == null || !active.value.isInitialized) return;
            if (active.value.isPlaying) {
              active.pause();
            } else {
              active.play();
            }
          },
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
            final active = controller;
            if (active == null || !active.value.isInitialized) return;
            if (vod) {
              final target = active.value.position - const Duration(seconds: 10);
              active.seekTo(target < Duration.zero ? Duration.zero : target);
            } else {
              change(-1);
            }
          },
          const SingleActivator(LogicalKeyboardKey.arrowRight): () {
            final active = controller;
            if (active == null || !active.value.isInitialized) return;
            if (vod) {
              final target = active.value.position + const Duration(seconds: 10);
              active.seekTo(target > active.value.duration ? active.value.duration : target);
            } else {
              change(1);
            }
          },
          const SingleActivator(LogicalKeyboardKey.arrowUp): () {
            setVolume((volume + 0.1).clamp(0.0, 1.0).toDouble());
          },
          const SingleActivator(LogicalKeyboardKey.arrowDown): () {
            setVolume((volume - 0.1).clamp(0.0, 1.0).toDouble());
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            Navigator.of(context).maybePop();
          },
        },
        child: Focus(
          autofocus: true,
          child: SafeArea(child: Column(children: [
        Expanded(child: Center(child: loading ? Column(mainAxisSize: MainAxisSize.min, children: [const CircularProgressIndicator(), const SizedBox(height: 12), Text(playbackStatus)]) : error != null ?
          SingleChildScrollView(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.error_outline, color: Colors.orange, size: 48),
            const Text('Playback failed. Source may be offline, restricted or unsupported.'),
            if (vod && (current.url.contains('wikimedia.org') || current.url.contains('download.blender.org'))) TextButton(onPressed: () => launchUrl(Uri.https(current.group.startsWith('Series') ? 'morevnaproject.org' : 'studio.blender.org', current.group.startsWith('Series') ? '/pepper-and-carrot/' : '/films/'), mode: LaunchMode.externalApplication), child: const Text('Open official source website')),
            Text(error!, maxLines: 5, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
            TextButton(onPressed: initializePlayer, child: const Text('Retry')),
          ])) : p == null ? const Text('No video') : AspectRatio(aspectRatio: p.value.aspectRatio > 0 ? p.value.aspectRatio : 16/9, child: VideoPlayer(p)))),
        if (p != null) ValueListenableBuilder<VideoPlayerValue>(valueListenable: p, builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
          if (v.hasError) TextButton(onPressed: () { sourceIndex = (sourceIndex + 1) % (current.alternatives.length + 1); initializePlayer(); }, child: const Text('Playback error – retry / next source')),
           if (v.isBuffering) const LinearProgressIndicator(),
          if (vod && v.duration.inMilliseconds > 0) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(formatPlaybackTime(v.position),
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  Text(formatPlaybackTime(v.duration),
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
            ),
            VideoProgressIndicator(p, allowScrubbing: true,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
          ],
          IconButton(tooltip: 'Play / Pause', onPressed: () { if (v.isPlaying) { p.pause(); } else { p.play(); } }, icon: Icon(v.isPlaying ? Icons.pause_circle : Icons.play_circle, size: 40)),
        ])),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(tooltip: 'Previous', onPressed: queue.length > 1 ? () => change(-1) : null, icon: const Icon(Icons.skip_previous)),
          IconButton(tooltip: 'Mute', onPressed: () { if (volume > 0) { previousVolume = volume; setVolume(0); } else { setVolume(previousVolume); } }, icon: Icon(volume == 0 ? Icons.volume_off : Icons.volume_up)),
          Flexible(child: SizedBox(width: 180, child: Slider(value: volume, onChanged: setVolume))),
          IconButton(tooltip: 'Next', onPressed: queue.length > 1 ? () => change(1) : null, icon: const Icon(Icons.skip_next)),
          IconButton(tooltip: 'Next stream source', onPressed: current.alternatives.isEmpty ? null : () { sourceIndex = (sourceIndex + 1) % (current.alternatives.length + 1); initializePlayer(); }, icon: const Icon(Icons.swap_horiz)),
          IconButton(tooltip: 'Full screen', onPressed: toggleFull, icon: Icon(full ? Icons.fullscreen_exit : Icons.fullscreen)),
        ]),
      ])),
        ),
      ),
    );
  }
}


class TmdbCatalog extends StatefulWidget {
  final String apiKey, query;
  final bool tv, mobile;
  final List<IPTVChannel> playlistItems;
  const TmdbCatalog({super.key, required this.apiKey, required this.query, required this.tv, required this.mobile, required this.playlistItems});
  @override
  State<TmdbCatalog> createState() => _TmdbCatalogState();
}
class _TmdbCatalogState extends State<TmdbCatalog> {
  Timer? debounce;
  int request = 0, page = 1, total = 1;
  bool busy = false;
  String? error;
  int genre = 0;
  bool freeOnly = false;
  List<Map<String, dynamic>> items = [], genres = [];
  String get kind => widget.tv ? 'tv' : 'movie';
  Future<Map<String, dynamic>> getData(String path, [Map<String, String> params = const {}]) async {
    final uri = Uri.https('api.themoviedb.org', '/3/$path', {'api_key': widget.apiKey, 'language': 'fr-FR', ...params});
    final r = await http.get(uri).timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw Exception('TMDB HTTP ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }
  @override
  void initState() { super.initState(); if (widget.apiKey.isNotEmpty) { load(); loadGenres(); } }
  Future<void> loadGenres() async {
    try {
      final data = await getData('genre/$kind/list');
      if (mounted) setState(() => genres = List<Map<String, dynamic>>.from(data['genres'] as List));
    } catch (_) {}
  }
  @override
  void didUpdateWidget(covariant TmdbCatalog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      debounce?.cancel(); request++;
      debounce = Timer(const Duration(milliseconds: 450), () { if (mounted && widget.apiKey.isNotEmpty) load(); });
    }
  }
  @override
  void dispose() { debounce?.cancel(); request++; super.dispose(); }
  Future<void> load({bool more = false}) async {
    final id = ++request;
    final nextPage = more ? page + 1 : 1;
    final q = widget.query.trim();
    setState(() { busy = true; error = null; if (!more) items = []; });
    try {
      final path = q.isNotEmpty ? 'search/$kind' : (genre != 0 || freeOnly) ? 'discover/$kind' : '$kind/popular';
      final data = await getData(path, {'page': '$nextPage', 'include_adult': 'false', if (q.isNotEmpty) 'query': q, if (q.isEmpty && genre != 0) 'with_genres': '$genre', if (q.isEmpty && freeOnly) ...{'watch_region': 'MA', 'with_watch_monetization_types': 'free|ads', 'sort_by': 'popularity.desc'}});
      final rows = List<Map<String, dynamic>>.from(data['results'] as List);
      if (!mounted || id != request) return;
      setState(() { items.addAll(rows); page = nextPage; total = (data['total_pages'] as num?)?.toInt() ?? 1; busy = false; });
    } catch (e) {
      if (mounted && id == request) setState(() { busy = false; error = e.toString().contains('HTTP 401') ? 'Invalid TMDB API key (401).' : 'TMDB unavailable. Check connection and retry.'; });
    }
  }
  String title(Map<String, dynamic> m) => (m['title'] ?? m['name'] ?? 'Unknown').toString();

  IPTVChannel? findMovieSource(Map<String, dynamic> movie) {
    final expectedTitles = {
      for (final value in [movie['title'], movie['original_title']])
        if (value is String && value.trim().isNotEmpty)
          value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim(),
    }..remove('');
    if (expectedTitles.isEmpty) return null;
    final releaseDate = (movie['release_date'] ?? '').toString();
    final year = releaseDate.length >= 4 ? releaseDate.substring(0, 4) : '';
    for (final channel in widget.playlistItems) {
      final group = channel.group.toLowerCase();
      final path = Uri.tryParse(channel.url)?.path.toLowerCase() ?? '';
      final isSeries = RegExp(r'\b(series|tv shows|episodes)\b').hasMatch(group) || RegExp(r'\bs\d{1,2}e\d{1,3}\b', caseSensitive: false).hasMatch(channel.name);
      final isMovie = RegExp(r'\b(movies|films|vod|cinema)\b').hasMatch(group) || RegExp(r'\.(mp4|mkv|webm|mov)$').hasMatch(path);
      if (isSeries || !isMovie) continue;
      final candidate = ' ${channel.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim()} ';
      if (!expectedTitles.any((title) => candidate.contains(' $title '))) continue;
      final sourceYear = RegExp(r'\b(19|20)\d{2}\b').firstMatch(channel.name)?.group(0);
      if (year.isNotEmpty && sourceYear != null && sourceYear != year) continue;
      return channel;
    }
    return null;
  }

  IPTVChannel? findEpisodeSource(String seriesTitle, int season, int episode) {
    if (season < 0 || episode < 1) return null;
    String normalize(String value) => value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    const stopWords = {'the', 'and', 'for', 'of', 'a', 'an', 'to', 'in', 'on'};
    final words = normalize(seriesTitle).split(' ')
        .where((word) => word.isNotEmpty && !stopWords.contains(word)).toList();
    if (words.isEmpty) return null;
    final episodePatterns = [
      RegExp(r'\bseason\s+0*' + season.toString() + r'\s+episode\s+0*' + episode.toString() + r'\b', caseSensitive: false),
      RegExp(r'\b' + season.toString() + r'x0*' + episode.toString() + r'\b', caseSensitive: false),
    ];
    for (final channel in widget.playlistItems) {
      final metadata = '${channel.name} ${channel.group}';
      final candidateWords = normalize(metadata).split(' ').toSet();
      if (!words.every(candidateWords.contains)) continue;
      if (episodePatterns.any((pattern) => pattern.hasMatch(metadata))) return channel;
    }
    return null;
  }

  Future<void> details(Map<String, dynamic> m) async {
    final id = m['id'];
    if (id is! int) return;
    final movieSource = widget.tv ? null : findMovieSource(m);
    final detailFuture = getData('$kind/$id');
    final providerFuture = getData('$kind/$id/watch/providers');
    final trailerFuture = getData('$kind/$id/videos');
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text(title(m)),
      content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text((m['overview'] ?? '').toString()),
        Text('Rating: ${m['vote_average']} • ${m['release_date'] ?? m['first_air_date'] ?? ''}'),
        if (movieSource != null) Padding(padding: const EdgeInsets.only(top: 12), child: FilledButton.icon(
          onPressed: () {
            Navigator.pop(ctx);
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: movieSource, queue: [movieSource], onDemand: true)));
          },
          icon: const Icon(Icons.play_arrow), label: const Text('PLAY FROM MY PLAYLIST'),
        )),
        if (!widget.tv && movieSource == null) const Padding(padding: EdgeInsets.only(top: 8), child: Text('No matching movie stream found in your playlists. Add an authorized M3U VOD source to enable playback.')),
        const SizedBox(height: 12),
        FutureBuilder<Map<String, dynamic>>(future: detailFuture, builder: (_, snap) {
          if (snap.hasError) return const Text('Details unavailable');
          if (!snap.hasData) return const LinearProgressIndicator();
          final d = snap.data!;
          final seasons = d['seasons'];
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (seasons is List) ...seasons.whereType<Map<String, dynamic>>().map((season) => ExpansionTile(
              title: Text('${season['name']} (${season['episode_count']} episodes)'),
              children: [TextButton(onPressed: () => episodes(id, season['season_number'], title(m)), child: const Text('View episodes'))],
            )),
          ]);
        }),
        const SizedBox(height: 12), const Text('Where to watch in Morocco (JustWatch)'),
        FutureBuilder<Map<String, dynamic>>(future: providerFuture, builder: (_, snap) {
          if (snap.hasError) return const Text('Providers unavailable');
          if (!snap.hasData) return const LinearProgressIndicator();
          final region = (snap.data!['results'] as Map?)?['MA'];
          if (region is! Map) return const Text('No provider listed for Morocco.');
          final free = ['free', 'ads'].any((type) => region[type] is List && (region[type] as List).isNotEmpty);
          final paid = ['flatrate', 'rent', 'buy'].any((type) => region[type] is List && (region[type] as List).isNotEmpty);
          final link = region['link'];
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final type in ['free', 'ads', 'flatrate', 'rent', 'buy'])
              if (region[type] is List && (region[type] as List).isNotEmpty)
                Text('${{'free': 'Free', 'ads': 'Free with ads', 'flatrate': 'Subscription', 'rent': 'Rent', 'buy': 'Buy'}[type]}: ${(region[type] as List).map((p) => p['provider_name']).join(', ')}'),
            if (free && link is String) FilledButton.icon(onPressed: () => openExternal(link), icon: const Icon(Icons.open_in_new), label: const Text('WATCH FREE – options')),
            if (!free) const Text('No free offer listed in Morocco.'),
            if (paid && link is String) OutlinedButton(onPressed: () => openExternal(link), child: const Text('Paid viewing options')),
          ]);
        }),
        FutureBuilder<Map<String, dynamic>>(future: trailerFuture, builder: (_, snap) {
          final rows = snap.data?['results'];
          if (rows is! List) return const SizedBox.shrink();
          final trailers = rows.whereType<Map<String, dynamic>>().where((v) => v['site'] == 'YouTube' && v['type'] == 'Trailer' && v['official'] == true && v['key'] is String).toList();
          if (trailers.isEmpty) return const SizedBox.shrink();
          final key = trailers.first['key'] as String;
          return OutlinedButton.icon(onPressed: () => openExternal(Uri.https('www.youtube.com', '/watch', {'v': key}).toString()), icon: const Icon(Icons.play_arrow), label: const Text('TRAILER'));
        }),
        const Text('Availability from JustWatch. Opens viewing options in your browser, not a direct video. Offers may change.'),
      ]))), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }
  Future<void> openExternal(String link) async {
    final uri = Uri.tryParse(link);
    bool opened = false;
    if (uri != null && uri.scheme == 'https' && ['www.themoviedb.org', 'themoviedb.org', 'www.youtube.com'].contains(uri.host)) {
      try { opened = await launchUrl(uri, mode: LaunchMode.externalApplication); } catch (_) {}
    }
    if (!opened && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open browser.')));
  }
  void episodes(int id, dynamic season, String seriesTitle) {
    final seasonNumber = season is num ? season.toInt() : int.tryParse('$season') ?? 0;
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(title: Text('Season $seasonNumber'),
      content: SizedBox(width: 480, child: FutureBuilder<Map<String, dynamic>>(future: getData('tv/$id/season/$seasonNumber'), builder: (_, snap) {
        if (snap.hasError) return const Text('Episodes unavailable');
        if (!snap.hasData) return const LinearProgressIndicator();
        final rows = snap.data!['episodes'] as List? ?? [];
        if (rows.isEmpty) return const Text('No episodes listed for this season.');
        return SingleChildScrollView(child: Column(children: rows.map((raw) {
          final episode = raw as Map<String, dynamic>;
          final number = (episode['episode_number'] as num?)?.toInt() ?? 0;
          final source = findEpisodeSource(seriesTitle, seasonNumber, number);
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('$number. ${episode['name'] ?? 'Episode'}'),
            subtitle: Text(source != null ? 'Matching playlist stream found' : 'No matching stream in your playlists'),
            trailing: Icon(source != null ? Icons.play_circle_fill : Icons.info_outline, color: source != null ? blue : Colors.white38),
            onTap: source == null ? null : () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: source, queue: [source], onDemand: true)));
            },
          );
        }).toList()));
      })), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))]));
  }
  @override
  Widget build(BuildContext context) {
    if (widget.apiKey.isEmpty) return const Center(child: Text('Enter your TMDB API key above.'));
    return Column(children: [
      const Text('This product uses the TMDB API but is not endorsed or certified by TMDB.', textAlign: TextAlign.center, style: TextStyle(fontSize: 10)),
      if (widget.query.trim().isEmpty) FilterChip(label: const Text('Free in Morocco'), selected: freeOnly, onSelected: (v) { freeOnly = v; load(); }),
      if (widget.query.trim().isEmpty) SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        ChoiceChip(label: const Text('All'), selected: genre == 0, onSelected: (_) { genre = 0; load(); }),
        ...genres.map((g) => ChoiceChip(label: Text('${g['name']}'), selected: genre == g['id'], onSelected: (_) { genre = g['id'] as int; load(); })),
      ])),
      if (widget.query.trim().isNotEmpty && freeOnly) const Text('Search shows all titles; check free offers in details.'),
      if (busy) const LinearProgressIndicator(),
      if (error != null) TextButton(onPressed: () => load(), child: Text('$error Retry')),
      Expanded(child: GridView.builder(padding: const EdgeInsets.all(12), gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: widget.mobile ? 2 : 4, mainAxisExtent: 245, crossAxisSpacing: 12, mainAxisSpacing: 12), itemCount: items.length, itemBuilder: (_, i) {
        final m = items[i]; final poster = m['poster_path'];
        return Material(color: panel, borderRadius: BorderRadius.circular(12), clipBehavior: Clip.antiAlias, child: InkWell(onTap: () => details(m), child: Column(children: [
          Expanded(child: SizedBox(width: double.infinity, child: poster is String ? Image.network('https://image.tmdb.org/t/p/w500$poster', fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.movie)) : const Icon(Icons.movie))),
          Padding(padding: const EdgeInsets.all(8), child: Text(title(m), maxLines: 2, overflow: TextOverflow.ellipsis)),
          const Text('Details / Where to watch', style: TextStyle(color: blue, fontSize: 11)),
        ])));
      })),
      if (!busy && error == null && items.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No titles found. Try another filter or Open films / series.')),
      if (!busy && page < total && page < 500) TextButton(onPressed: () => load(more: true), child: const Text('Load more')),
    ]);
  }
}

class WebSourcePage extends StatefulWidget {
  final String title, url;
  const WebSourcePage({super.key, required this.title, required this.url});
  @override
  State<WebSourcePage> createState() => _WebSourcePageState();
}
class _WebSourcePageState extends State<WebSourcePage> {
  late final WebViewController web;
  int progress = 0;
  @override
  void initState() {
    super.initState();
    web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(onProgress: (p) { if (mounted) setState(() => progress = p); }, onNavigationRequest: (r) { final u = Uri.tryParse(r.url); return u?.scheme == 'https' ? NavigationDecision.navigate : NavigationDecision.prevent; }))
      ..loadRequest(Uri.parse(widget.url));
  }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(widget.title), actions: [IconButton(tooltip: 'Web back', onPressed: () async { if (await web.canGoBack()) await web.goBack(); }, icon: const Icon(Icons.arrow_back)), IconButton(tooltip: 'Refresh', onPressed: () => web.reload(), icon: const Icon(Icons.refresh)), IconButton(tooltip: 'Open browser', onPressed: () => launchUrl(Uri.parse(widget.url), mode: LaunchMode.externalApplication), icon: const Icon(Icons.open_in_new))]), body: Column(children: [if (progress < 100) LinearProgressIndicator(value: progress / 100), Expanded(child: WebViewWidget(controller: web))]));
}
