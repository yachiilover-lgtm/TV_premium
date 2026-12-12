import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';

void main() {
  runApp(const TVPremiumApp());
}

const Color bgColor = Color(0xFF080D1A);
const Color cardColor = Color(0xFF141E32);
const Color accentColor = Color(0xFF1688FF);

class TVPremiumApp extends StatelessWidget {
  const TVPremiumApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'TV PREMIUM',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bgColor,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accentColor,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class Channel {
  final String name;
  final String url;
  final String logo;
  final String group;

  Channel({
    required this.name,
    required this.url,
    this.logo = '',
    this.group = 'Other',
  });
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selectedTab = 0;

  bool loading = false;
  String error = '';

  List<Channel> channels = [];
  List<Channel> favorites = [];

  final TextEditingController searchController =
      TextEditingController();

  final List<Map<String, String>> playlists = [
    {
      'name': 'Morocco',
      'url': 'https://iptv-org.github.io/iptv/countries/ma.m3u',
    },
    {
      'name': 'All Channels',
      'url': 'https://iptv-org.github.io/iptv/index.m3u',
    },
    {
      'name': 'Sports',
      'url': 'https://iptv-org.github.io/iptv/categories/sports.m3u',
    },
  ];

  @override
  void initState() {
    super.initState();
    loadPlaylist(0);
  }

  Future<void> loadPlaylist(int index) async {
    setState(() {
      loading = true;
      error = '';
      channels = [];
      selectedTab = index;
    });

    try {
      final response = await http
          .get(Uri.parse(playlists[index]['url']!))
          .timeout(const Duration(seconds: 40));

      if (response.statusCode != 200) {
        throw Exception('Playlist unavailable');
      }

      final parsed = parseM3U(response.body);

      if (!mounted) return;

      setState(() {
        channels = parsed;
        loading = false;
      });

      if (parsed.isEmpty) {
        setState(() {
          error = 'No channels found.';
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
        error = 'Unable to load channels. Check your internet connection.';
      });
    }
  }

  List<Channel> parseM3U(String content) {
    final lines = content.split(RegExp(r'\r?\n'));
    final List<Channel> result = [];

    String name = '';
    String logo = '';
    String group = 'Other';

    for (final rawLine in lines) {
      final line = rawLine.trim();

      if (line.startsWith('#EXTINF')) {
        final commaIndex = line.lastIndexOf(',');

        name = commaIndex >= 0
            ? line.substring(commaIndex + 1).trim()
            : 'Unknown Channel';

        final logoMatch =
            RegExp(r'tvg-logo="([^"]*)"').firstMatch(line);

        final groupMatch =
            RegExp(r'group-title="([^"]*)"').firstMatch(line);

        logo = logoMatch?.group(1) ?? '';
        group = groupMatch?.group(1) ?? 'Other';
      } else if (line.isNotEmpty &&
          !line.startsWith('#') &&
          (line.startsWith('http://') ||
              line.startsWith('https://'))) {
        result.add(
          Channel(
            name: name.isEmpty ? 'Unknown Channel' : name,
            url: line,
            logo: logo,
            group: group,
          ),
        );

        name = '';
        logo = '';
        group = 'Other';
      }
    }

    return result;
  }

  List<Channel> get filteredChannels {
    final query = searchController.text.toLowerCase();

    final source = selectedTab == 3 ? favorites : channels;

    return source.where((channel) {
      return channel.name.toLowerCase().contains(query) ||
          channel.group.toLowerCase().contains(query);
    }).toList();
  }

  void toggleFavorite(Channel channel) {
    setState(() {
      if (favorites.any((c) => c.url == channel.url)) {
        favorites.removeWhere((c) => c.url == channel.url);
      } else {
        favorites.add(channel);
      }
    });
  }

  bool isFavorite(Channel channel) {
    return favorites.any((c) => c.url == channel.url);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: bgColor,
        title: const Row(
          children: [
            Icon(Icons.live_tv, color: accentColor, size: 30),
            SizedBox(width: 10),
            Text(
              'TV PREMIUM',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () {
              setState(() {
                searchController.clear();
              });
            },
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),

      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(
              controller: searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search channels...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: cardColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                categoryButton('🇲🇦 Morocco', 0),
                categoryButton('🌍 All Channels', 1),
                categoryButton('⚽ Sports', 2),
                categoryButton('❤️ Favorites', 3),
              ],
            ),
          ),

          const SizedBox(height: 12),

          Expanded(
            child: selectedTab == 3
                ? buildChannelList(filteredChannels)
                : loading
                    ? const Center(
                        child: CircularProgressIndicator(),
                      )
                    : error.isNotEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.wifi_off,
                                  size: 55,
                                  color: Colors.grey,
                                ),
                                const SizedBox(height: 15),
                                Text(error),
                                const SizedBox(height: 15),
                                ElevatedButton(
                                  onPressed: () =>
                                      loadPlaylist(selectedTab),
                                  child: const Text('Try Again'),
                                ),
                              ],
                            ),
                          )
                        : buildChannelList(filteredChannels),
          ),
        ],
      ),
    );
  }

  Widget categoryButton(String title, int index) {
    final active = selectedTab == index;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ElevatedButton(
        onPressed: () {
          if (index == 3) {
            setState(() {
              selectedTab = 3;
            });
          } else {
            loadPlaylist(index);
          }
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: active ? accentColor : cardColor,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(title),
      ),
    );
  }

  Widget buildChannelList(List<Channel> list) {
    if (list.isEmpty) {
      return const Center(
        child: Text(
          'No channels available',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        int columns = 2;

        if (constraints.maxWidth > 1000) {
          columns = 5;
        } else if (constraints.maxWidth > 650) {
          columns = 4;
        } else if (constraints.maxWidth > 450) {
          columns = 3;
        }

        return GridView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: list.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.15,
          ),
          itemBuilder: (context, index) {
            final channel = list[index];

            return InkWell(
              borderRadius: BorderRadius.circular(15),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PlayerPage(channel: channel),
                  ),
                );
              },
              child: Container(
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: Colors.white.withOpacity(0.06),
                  ),
                ),
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Expanded(
                      child: channel.logo.isNotEmpty
                          ? Image.network(
                              channel.logo,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(
                                Icons.live_tv,
                                size: 40,
                                color: accentColor,
                              ),
                            )
                          : const Icon(
                              Icons.live_tv,
                              size: 40,
                              color: accentColor,
                            ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      channel.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      channel.group,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.grey,
                        fontSize: 10,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => toggleFavorite(channel),
                      icon: Icon(
                        isFavorite(channel)
                            ? Icons.favorite
                            : Icons.favorite_border,
                        color: isFavorite(channel)
                            ? Colors.red
                            : Colors.white70,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class PlayerPage extends StatefulWidget {
  final Channel channel;

  const PlayerPage({super.key, required this.channel});

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  VideoPlayerController? controller;
  bool loading = true;
  String error = '';

  @override
  void initState() {
    super.initState();
    initializePlayer();
  }

  Future<void> initializePlayer() async {
    try {
      final video = VideoPlayerController.networkUrl(
        Uri.parse(widget.channel.url),
      );

      controller = video;

      await video.initialize();

      if (!mounted) return;

      setState(() {
        loading = false;
      });

      await video.play();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
        error = 'This channel could not be played.';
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
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.channel.name),
        backgroundColor: bgColor,
      ),
      body: Center(
        child: loading
            ? const CircularProgressIndicator()
            : error.isNotEmpty
                ? Text(error)
                : controller != null
                    ? AspectRatio(
                        aspectRatio:
                            controller!.value.aspectRatio > 0
                                ? controller!.value.aspectRatio
                                : 16 / 9,
                        child: Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            VideoPlayer(controller!),
                            VideoProgressIndicator(
                              controller!,
                              allowScrubbing: true,
                              padding: const EdgeInsets.all(10),
                            ),
                            Center(
                              child: IconButton(
                                iconSize: 55,
                                onPressed: () {
                                  setState(() {
                                    controller!.value.isPlaying
                                        ? controller!.pause()
                                        : controller!.play();
                                  });
                                },
                                icon: Icon(
                                  controller!.value.isPlaying
                                      ? Icons.pause_circle
                                      : Icons.play_circle,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : const Text('Player unavailable'),
      ),
    );
  }
}
