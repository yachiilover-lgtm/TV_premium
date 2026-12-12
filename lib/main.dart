import 'package:flutter/material.dart';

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
    ['Demo Channel 1', 'Entertainment'],
    ['Demo Channel 2', 'Sports'],
    ['Demo Channel 3', 'News'],
    ['Demo Channel 4', 'Movies'],
    ['Demo Channel 5', 'Documentary'],
    ['Demo Channel 6', 'Music'],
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
            'Version 3.0',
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
        return contentPage('Live TV', channels, mobile);
      case 2:
        return mediaPage('Movies', movies, mobile);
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

  Widget contentPage(
    String title,
    List<List<String>> items,
    bool mobile,
  ) {
    final filtered = items.where((item) {
      return item[0].toLowerCase().contains(search.toLowerCase());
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
                ? emptyState('No channels found')
                : GridView.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: mobile ? 1 : 3,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                      childAspectRatio: mobile ? 2.8 : 2.1,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      return channelCard(filtered[i]);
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
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white10),
      ),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 45,
            height: 45,
            decoration: BoxDecoration(
              color: blue.withOpacity(0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.live_tv, color: blue),
          ),
          const SizedBox(width: 12),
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
                Text(
                  item[1],
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const Text(
                  'DEMO • No stream',
                  style: TextStyle(
                    color: Colors.orangeAccent,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => showMessage('Connect your playlist first.'),
            icon: const Icon(Icons.play_circle_outline, color: blue),
          ),
        ],
      ),
    );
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
    final all = [...movies, ...series];
    final filtered = all.where((item) {
      return favorites.contains(item[1]) &&
          item[1].toLowerCase().contains(search.toLowerCase());
    }).toList();

    return Padding(
      padding: EdgeInsets.all(mobile ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          pageTitle('Favorites'),
          const SizedBox(height: 18),
          Expanded(
            child: filtered.isEmpty
                ? emptyState('Your favorites will appear here')
                : GridView.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: mobile ? 2 : 4,
                      crossAxisSpacing: 13,
                      mainAxisSpacing: 15,
                      childAspectRatio: mobile ? 0.68 : 0.78,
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
            'Version 3.0',
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () => showMessage(
              'Playlist integration will be added next.',
            ),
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
