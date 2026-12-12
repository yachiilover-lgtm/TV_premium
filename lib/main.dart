import 'package:flutter/material.dart';

void main() {
  runApp(const TVPremium());
}

const bg = Color(0xFF070D1B);
const panel = Color(0xFF111C32);
const blue = Color(0xFF168BFF);

class TVPremium extends StatelessWidget {
  const TVPremium({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TV PREMIUM',
      debugShowCheckedModeBanner: false,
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

  final channels = [
    ['Demo Channel 1', 'Entertainment', '01'],
    ['Demo Channel 2', 'Sports', '02'],
    ['Demo Channel 3', 'News', '03'],
    ['Demo Channel 4', 'Movies', '04'],
    ['Demo Channel 5', 'Documentary', '05'],
    ['Demo Channel 6', 'Music', '06'],
  ];

  final movies = [
    ['ACTION', 'Action Movie'],
    ['DRAMA', 'The Last Story'],
    ['SCI-FI', 'Future World'],
    ['COMEDY', 'Funny Days'],
    ['THRILLER', 'Dark Mystery'],
    ['ADVENTURE', 'Wild Journey'],
  ];

  final series = [
    ['SERIES 01', 'The Beginning'],
    ['SERIES 02', 'Hidden Truth'],
    ['SERIES 03', 'New Generation'],
    ['SERIES 04', 'The Journey'],
  ];

  final Set<String> favorites = {};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            sidebar(),
            Expanded(
              child: Column(
                children: [
                  topBar(),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: page(),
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

  Widget sidebar() {
    return Container(
      width: 205,
      color: const Color(0xFF0C1528),
      padding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 25,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.play_circle_fill, color: blue, size: 31),
              SizedBox(width: 9),
              Text(
                'TV PREMIUM',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 40),
          ...List.generate(menus.length, (i) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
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
                      horizontal: 13,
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
                        const SizedBox(width: 13),
                        Text(
                          menus[i],
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
          const Spacer(),
          const Divider(color: Colors.white12),
          const Text(
            'PREMIUM EXPERIENCE',
            style: TextStyle(
              color: Colors.white38,
              fontSize: 10,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Version 2.0',
            style: TextStyle(color: Colors.white54),
          ),
        ],
      ),
    );
  }

  Widget topBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 30,
        vertical: 20,
      ),
      child: Row(
        children: [
          Text(
            menus[selected],
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Spacer(),
          SizedBox(
            width: 220,
            height: 40,
            child: TextField(
              onChanged: (value) {
                setState(() => search = value);
              },
              decoration: InputDecoration(
                hintText: 'Search...',
                prefixIcon: const Icon(Icons.search, size: 19),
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
          const SizedBox(width: 18),
          const CircleAvatar(
            backgroundColor: blue,
            child: Icon(Icons.person),
          ),
        ],
      ),
    );
  }

  Widget page() {
    switch (selected) {
      case 1:
        return contentPage('Live TV', channels);
      case 2:
        return mediaPage('Movies', movies);
      case 3:
        return mediaPage('Series', series);
      case 4:
        return favoritesPage();
      case 5:
        return settingsPage();
      default:
        return homePage();
    }
  }

  Widget homePage() {
    return SingleChildScrollView(
      key: const ValueKey('home'),
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            height: 220,
            padding: const EdgeInsets.all(30),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF1255A4),
                  Color(0xFF101B38),
                ],
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'WELCOME TO TV PREMIUM',
                  style: TextStyle(
                    color: Color(0xFF80C5FF),
                    letterSpacing: 2,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 15),
                const Text(
                  'Entertainment\nWithout Limits.',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 15),
                const Text(
                  'Your entertainment experience starts here.',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          const Text(
            'EXPLORE',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 17),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 3,
            childAspectRatio: 2.1,
            mainAxisSpacing: 15,
            crossAxisSpacing: 15,
            children: [
              categoryCard('Live TV', Icons.live_tv, 1),
              categoryCard('Movies', Icons.movie, 2),
              categoryCard('Series', Icons.video_library, 3),
              categoryCard('Favorites', Icons.favorite, 4),
              categoryCard('Settings', Icons.settings, 5),
              categoryCard('Search', Icons.search, 0),
            ],
          ),
          const SizedBox(height: 30),
          const Text(
            'YOUR ENTERTAINMENT HUB',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Connect your authorized playlist to start watching.',
            style: TextStyle(color: Colors.white54),
          ),
        ],
      ),
    );
  }

  Widget categoryCard(String title, IconData icon, int page) {
    return InkWell(
      onTap: () => setState(() => selected = page),
      borderRadius: BorderRadius.circular(15),
      child: Container(
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: blue, size: 25),
            const SizedBox(width: 12),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget contentPage(
    String title,
    List<List<String>> items,
  ) {
    final filtered = items.where((item) {
      return item[0].toLowerCase().contains(search.toLowerCase());
    }).toList();

    return Padding(
      key: ValueKey(title),
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          sectionTitle(title),
          const SizedBox(height: 20),
          Expanded(
            child: filtered.isEmpty
                ? emptyState('No channels found')
                : GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 18,
                      mainAxisSpacing: 18,
                      childAspectRatio: 2.1,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final item = filtered[i];
                      return channelCard(item);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget channelCard(List<String> item) {
    return Container(
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      padding: const EdgeInsets.all(15),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: blue.withOpacity(0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.live_tv, color: blue),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item[0],
                  style: const TextStyle(fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 5),
                Text(
                  item[1],
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 12,
                  ),
                ),
                const Text(
                  'DEMO • No stream connected',
                  style: TextStyle(
                    color: Colors.orangeAccent,
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () {
              showMessage('Connect a playlist to watch this channel.');
            },
            icon: const Icon(Icons.play_circle_outline, color: blue),
          ),
        ],
      ),
    );
  }

  Widget mediaPage(String title, List<List<String>> items) {
    final filtered = items.where((item) {
      return item[1].toLowerCase().contains(search.toLowerCase());
    }).toList();

    return Padding(
      key: ValueKey(title),
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          sectionTitle(title),
          const SizedBox(height: 20),
          Expanded(
            child: GridView.builder(
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                crossAxisSpacing: 18,
                mainAxisSpacing: 18,
                childAspectRatio: 0.78,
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
      onTap: () {
        showMessage('Demo content. Add your authorized playlist first.');
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF174A85),
                      Color(0xFF10182C),
                    ],
                  ),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      type == 'Movies'
                          ? Icons.movie_outlined
                          : Icons.video_library_outlined,
                      size: 65,
                      color: Colors.white30,
                    ),
                    Positioned(
                      top: 9,
                      left: 9,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: blue,
                          borderRadius: BorderRadius.circular(6),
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
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item[1],
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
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
                      size: 19,
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Text(
                'DEMO CONTENT',
                style: TextStyle(
                  color: Colors.white38,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget favoritesPage() {
    final all = [...movies, ...series];
    final filtered = all.where((item) {
      return favorites.contains(item[1]) &&
          item[1].toLowerCase().contains(search.toLowerCase());
    }).toList();

    return Padding(
      key: const ValueKey('favorites'),
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          sectionTitle('Favorites'),
          const SizedBox(height: 20),
          Expanded(
            child: filtered.isEmpty
                ? emptyState('Your favorites will appear here')
                : GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      crossAxisSpacing: 18,
                      mainAxisSpacing: 18,
                      childAspectRatio: 0.78,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      return mediaCard('Favorites', filtered[i]);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget settingsPage() {
    return Padding(
      key: const ValueKey('settings'),
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          sectionTitle('Settings'),
          const SizedBox(height: 25),
          settingTile(
            Icons.playlist_play,
            'Playlist',
            'No playlist connected',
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
            'Version 2.0',
          ),
          const SizedBox(height: 25),
          ElevatedButton.icon(
            onPressed: () {
              showMessage(
                'Playlist integration will be added in the next version.',
              );
            },
            icon: const Icon(Icons.add),
            label: const Text('Connect playlist'),
            style: ElevatedButton.styleFrom(
              backgroundColor: blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(
                horizontal: 22,
                vertical: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget settingTile(IconData icon, String title, String subtitle) {
    return Container(
      margin: const EdgeInsets.only(bottom: 13),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          Icon(icon, color: blue, size: 25),
          const SizedBox(width: 18),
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

  Widget sectionTitle(String title) {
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
            size: 65,
            color: Colors.white24,
          ),
          const SizedBox(height: 15),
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
