import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';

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

  String liveCategory = 'Morocco';
  int _loadRequest = 0;
  Timer? _refreshTimer;
  SharedPreferences? _prefs;
  final Map<String, IPTVChannel> savedChannels = {};
  String? customPlaylist;
  Map<String, String> get sources => {
    ...playlists,
    if (customPlaylist != null) 'My playlist': customPlaylist!,
  };

  Future<void> restorePreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        customPlaylist = prefs.getString('customPlaylist');
        for (final raw in prefs.getStringList('savedChannels') ?? <String>[]) {
          try {
            final data = jsonDecode(raw) as Map<String, dynamic>;
            final c = IPTVChannel(name: data['name'] as String,
              group: data['group'] as String, url: data['url'] as String,
              logo: data['logo'] as String?);
            savedChannels[c.url] = c;
          } catch (_) {}
        }
      });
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
        jsonEncode({'name': c.name, 'group': c.group, 'url': c.url, 'logo': c.logo})).toList());
    } catch (_) {
      if (mounted) showMessage('Could not save favorites.');
    }
  }

  Future<void> connectPlaylist() async {
    String input = customPlaylist ?? '';
    final value = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Connect authorized M3U playlist'),
      content: TextFormField(initialValue: input, onChanged: (v) => input = v,
        keyboardType: TextInputType.url, decoration: const InputDecoration(hintText: 'HTTPS playlist URL')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, input.trim()), child: const Text('Connect'))],
    ));
    if (!mounted || value == null) return;
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      showMessage('Enter a valid HTTPS playlist URL.'); return;
    }
    setState(() { customPlaylist = value; liveCategory = 'My playlist'; selected = 1; search = ''; });
    loadChannels();
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setString('customPlaylist', value);
    } catch (_) { if (mounted) showMessage('Playlist could not be saved.'); }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  bool loadingChannels = false;
  String? channelError;
  List<IPTVChannel> liveChannels = [];

  static const Map<String, String> playlists = {
    'Morocco': 'https://iptv-org.github.io/iptv/countries/ma.m3u',
    'France': 'https://iptv-org.github.io/iptv/countries/fr.m3u',
    'News': 'https://iptv-org.github.io/iptv/categories/news.m3u',
    'Kids': 'https://iptv-org.github.io/iptv/categories/kids.m3u',
    'Music': 'https://iptv-org.github.io/iptv/categories/music.m3u',
    'Sports': 'https://iptv-org.github.io/iptv/categories/sports.m3u',
    'International': 'https://iptv-org.github.io/iptv/index.m3u',
  };

  @override
  void initState() {
    super.initState();
    restorePreferences();
    loadChannels();
    _refreshTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      if (mounted && selected == 1 && !loadingChannels) loadChannels();
    });
  }

  Future<void> loadChannels() async {
    final request = ++_loadRequest;
    setState(() {
      loadingChannels = true;
      channelError = null;
      liveChannels = [];
    });

    try {
      final uri = Uri.parse(sources[liveCategory]!);
      final response = await http.get(uri).timeout(const Duration(seconds: 45));
      if (response.statusCode != 200) {
        throw Exception('Playlist server returned ${response.statusCode}');
      }

      final parsed = parseM3U(utf8.decode(response.bodyBytes, allowMalformed: true));
      if (!mounted || request != _loadRequest) return;
      setState(() {
        liveChannels = {for (final c in parsed) c.url: c}.values.toList();
        loadingChannels = false;
        if (parsed.isEmpty) {
          channelError = 'No channels were found in this playlist.';
        }
      });
    } catch (e) {
      if (!mounted || request != _loadRequest) return;
      setState(() {
        loadingChannels = false;
        channelError = 'Could not load channels. Check your internet and try again.';
      });
    }
  }

  List<IPTVChannel> parseM3U(String content) {
    final result = <IPTVChannel>[];
    String? name;
    String group = 'Live TV';
    String? logo;

    for (final rawLine in content.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.startsWith('#EXTINF')) {
        final comma = line.lastIndexOf(',');
        name = comma >= 0 ? line.substring(comma + 1).trim() : 'Unknown channel';
        final groupMatch = RegExp(r'group-title="([^"]*)"').firstMatch(line);
        final logoMatch = RegExp(r'tvg-logo="([^"]*)"').firstMatch(line);
        group = groupMatch?.group(1)?.trim().isNotEmpty == true
            ? groupMatch!.group(1)!.trim()
            : 'Live TV';
        logo = logoMatch?.group(1);
      } else if (line.isNotEmpty && !line.startsWith('#') && name != null) {
        if (line.startsWith('http://') || line.startsWith('https://')) {
          result.add(IPTVChannel(
            name: name,
            group: group,
            url: line,
            logo: logo,
          ));
        }
        name = null;
        group = 'Live TV';
        logo = null;
      }
    }
    return result;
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

  static const movieBase = 'https://storage.googleapis.com/gtv-videos-bucket/sample/';
  static const openMovies = [
    IPTVChannel(name: 'Big Buck Bunny', group: 'Animation', url: '${movieBase}BigBuckBunny.mp4', logo: '${movieBase}images/BigBuckBunny.jpg'),
    IPTVChannel(name: 'Sintel', group: 'Fantasy', url: '${movieBase}Sintel.mp4', logo: '${movieBase}images/Sintel.jpg'),
    IPTVChannel(name: 'Tears of Steel', group: 'Sci-Fi', url: '${movieBase}TearsOfSteel.mp4', logo: '${movieBase}images/TearsOfSteel.jpg'),
    IPTVChannel(name: 'Elephants Dream', group: 'Animation', url: '${movieBase}ElephantsDream.mp4', logo: '${movieBase}images/ElephantsDream.jpg'),
  ];
  static const movieDescriptions = [
    'A gentle rabbit faces three mischievous forest animals.',
    'A young traveler searches for her lost dragon.',
    'A team confronts a futuristic robotic threat.',
    'Two characters explore a surreal mechanical world.',
  ];
  String movieGenre = 'All';

  final series = [
    ['SERIES 01', 'The Beginning'],
    ['SERIES 02', 'Hidden Truth'],
    ['SERIES 03', 'New Generation'],
    ['SERIES 04', 'The Journey'],
  ];

  final Set<String> favorites = {};

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = constraints.maxWidth < 650;

        return Scaffold(
          body: SafeArea(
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
            'Version 4.2',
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
          if (value) setState(() => selected = i);
        },
        child: InkWell(
          autofocus: i == 0,
          onTap: () => setState(() => selected = i),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            decoration: BoxDecoration(
              color: selected == i
                  ? blue.withOpacity(0.85)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(icons[i], size: 21),
                const SizedBox(width: 12),
                Text(
                  menus[i],
                  style: const TextStyle(fontWeight: FontWeight.w600),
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
        indicatorColor: blue.withOpacity(0.25),
        selectedIndex: selected,
        onDestinationSelected: (i) {
          setState(() {
            selected = i;
            search = '';
          });
        },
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
        return moviesPage(mobile);
      case 3:
        return mediaPage('Series', series, mobile);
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
        setState(() {
          selected = target;
          search = '';
        });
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
    final filtered = liveChannels.where((channel) =>
        channel.name.toLowerCase().contains(query) ||
        channel.group.toLowerCase().contains(query)).toList();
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
                setState(() => liveCategory = category);
                loadChannels();
              },
            )).toList(),
          )),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('${filtered.length} channels')),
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
                        mainAxisExtent: 90,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (context, i) => liveChannelCard(filtered[i]),
                    )),
        ],
      ),
    );
  }

  Widget liveChannelCard(IPTVChannel channel) {
    return Material(
      color: panel,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ChannelPlayerPage(channel: channel),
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

  Widget moviesPage(bool mobile) {
    final query = search.trim().toLowerCase();
    final items = openMovies.where((c) =>
      (movieGenre == 'All' || c.group == movieGenre) &&
      (c.name.toLowerCase().contains(query) || c.group.toLowerCase().contains(query))).toList();
    return Padding(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        pageTitle('Movies'),
        const Text('Open films by Blender Foundation', style: TextStyle(color: Colors.white54)),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children:
          ['All', 'Animation', 'Fantasy', 'Sci-Fi'].map((g) => Padding(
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
                Expanded(child: SizedBox(width: double.infinity, child: Image.network(c.logo!, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(Icons.movie, size: 55, color: blue)))),
                Padding(padding: const EdgeInsets.all(8), child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(tooltip: 'Play', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: c))), icon: const Icon(Icons.play_circle, color: blue)),
                  IconButton(tooltip: 'Favorite', onPressed: () => toggleChannel(c), icon: Icon(savedChannels.containsKey(c.url) ? Icons.favorite : Icons.favorite_border, color: Colors.redAccent)),
                ]),
              ])));
          })),
      ]),
    );
  }

  void showMovie(IPTVChannel c) {
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text(c.name),
      content: Text('${movieDescriptions[openMovies.indexOf(c)]}\n\nBlender Foundation / Blender Institute. Creative Commons Attribution 3.0. Source: Blender Open Movies; video hosted in Google sample bucket.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        FilledButton.icon(onPressed: () { Navigator.pop(ctx); Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChannelPlayerPage(channel: c))); }, icon: const Icon(Icons.play_arrow), label: const Text('Play'))],
    ));
  }

  Widget mediaPage(
    String title,
    List<List<String>> items,
    bool mobile,
  ) {
    final filtered = items.where((item) {
      return item[1].toLowerCase().contains(search.toLowerCase());
    }).toList();

    return Padding(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          pageTitle(title),
          const SizedBox(height: 18),
          Expanded(
            child: filtered.isEmpty
                ? emptyState('No content found')
                : GridView.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: mobile ? 2 : 4,
                      crossAxisSpacing: 13,
                      mainAxisSpacing: 15,
                      childAspectRatio: mobile ? 0.68 : 0.78,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      return mediaCard(title, filtered[i]);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget mediaCard(String type, List<String> item) {
    final isFavorite = favorites.contains(item[1]);

    return InkWell(
      onTap: () => showMessage('Demo content. Playlist required.'),
      borderRadius: BorderRadius.circular(15),
      child: Container(
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xFF174A85),
                      Color(0xFF10182C),
                    ],
                  ),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(15),
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      type == 'Series'
                          ? Icons.video_library
                          : Icons.movie_outlined,
                      size: 55,
                      color: Colors.white30,
                    ),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: blue,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          item[0],
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 9,
                vertical: 7,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item[1],
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    onPressed: () {
                      setState(() {
                        if (isFavorite) {
                          favorites.remove(item[1]);
                        } else {
                          favorites.add(item[1]);
                        }
                      });
                    },
                    icon: Icon(
                      isFavorite ? Icons.favorite : Icons.favorite_border,
                      color: isFavorite ? Colors.redAccent : Colors.white54,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget favoritesPage(bool mobile) {
    final filtered = savedChannels.values.where((c) =>
      c.name.toLowerCase().contains(search.toLowerCase())).toList();
    return Padding(padding: EdgeInsets.all(mobile ? 16 : 28), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        pageTitle('Favorites'), const SizedBox(height: 18),
        Expanded(child: filtered.isEmpty ? emptyState('Your favorite channels and movies will appear here') :
          GridView.builder(gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: mobile ? 1 : 2, mainAxisExtent: 90,
            crossAxisSpacing: 14, mainAxisSpacing: 14), itemCount: filtered.length,
            itemBuilder: (_, i) => liveChannelCard(filtered[i]))),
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
            'Version 4.2',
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

  const IPTVChannel({
    required this.name,
    required this.group,
    required this.url,
    this.logo,
  });
}

class ChannelPlayerPage extends StatefulWidget {
  final IPTVChannel channel;

  const ChannelPlayerPage({super.key, required this.channel});

  @override
  State<ChannelPlayerPage> createState() => _ChannelPlayerPageState();
}

class _ChannelPlayerPageState extends State<ChannelPlayerPage> {
  VideoPlayerController? controller;
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    initializePlayer();
  }

  Future<void> initializePlayer() async {
    setState(() {
      loading = true;
      error = null;
    });

    final oldController = controller;
    controller = null;
    await oldController?.dispose();

    VideoPlayerController? pending;
    try {
      final next = VideoPlayerController.networkUrl(Uri.parse(widget.channel.url));
      pending = next;
      await next.initialize().timeout(const Duration(seconds: 30));
      await next.setLooping(false);
      if (!mounted) {
        await next.dispose();
        return;
      }
      setState(() {
        controller = next;
        loading = false;
      });
      await next.play();
    } catch (_) {
      if (controller == pending) controller = null;
      await pending?.dispose();
      if (!mounted) return;
      setState(() {
        loading = false;
        error = 'This stream is currently unavailable. Try another channel.';
      });
    }
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = controller;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.channel.name,
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: const Color(0xFF0C1528),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: loading
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 14),
                    Text('Connecting to stream...'),
                  ],
                )
              : error != null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline,
                            size: 52, color: Colors.orangeAccent),
                        const SizedBox(height: 12),
                        Text(error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: initializePlayer,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    )
                  : player != null && player.value.isInitialized
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AspectRatio(
                              aspectRatio: player.value.aspectRatio > 0
                                  ? player.value.aspectRatio
                                  : 16 / 9,
                              child: VideoPlayer(player),
                            ),
                            const SizedBox(height: 16),
                            IconButton(
                              iconSize: 48,
                              onPressed: () {
                                setState(() {
                                  if (player.value.isPlaying) {
                                    player.pause();
                                  } else {
                                    player.play();
                                  }
                                });
                              },
                              icon: Icon(
                                player.value.isPlaying
                                    ? Icons.pause_circle
                                    : Icons.play_circle,
                                color: blue,
                              ),
                            ),
                          ],
                        )
                      : const Text('Player could not be initialized.'),
        ),
      ),
    );
  }
}
