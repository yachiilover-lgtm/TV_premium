
import 'package:flutter/material.dart';

void main() {
  runApp(const TVPremium());
}

class TVPremium extends StatelessWidget {
  const TVPremium({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'TV PREMIUM',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF080F20),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF168BFF),
          brightness: Brightness.dark,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int selected = 0;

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            Container(
              width: 190,
              color: const Color(0xFF0D1830),
              padding: const EdgeInsets.symmetric(
                vertical: 28,
                horizontal: 14,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'TV PREMIUM',
                    style: TextStyle(
                      color: Color(0xFF2997FF),
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 40),
                  ...List.generate(menus.length, (i) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Focus(
                        onFocusChange: (focused) {
                          if (focused) {
                            setState(() => selected = i);
                          }
                        },
                        child: InkWell(
                          autofocus: i == 0,
                          onTap: () {
                            setState(() => selected = i);
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: selected == i
                                  ? const Color(0xFF1677E8)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(icons[i], size: 20),
                                const SizedBox(width: 12),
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
                  const Text(
                    'VERSION 1.0',
                    style: TextStyle(color: Colors.white38),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Welcome to TV PREMIUM',
                          style: TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Spacer(),
                        const Icon(Icons.search, size: 27),
                        const SizedBox(width: 12),
                        const CircleAvatar(
                          backgroundColor: Color(0xFF1677E8),
                          child: Icon(Icons.person),
                        ),
                      ],
                    ),
                    const SizedBox(height: 25),
                    Container(
                      height: 190,
                      width: double.infinity,
                      padding: const EdgeInsets.all(25),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFF123C78),
                            Color(0xFF101B38),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'YOUR ENTERTAINMENT',
                            style: TextStyle(
                              color: Color(0xFF70B9FF),
                              letterSpacing: 2,
                            ),
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Everything in one place.',
                            style: TextStyle(
                              fontSize: 27,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 10),
                          Text(
                            'Discover your entertainment experience.',
                            style: TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    const Text(
                      'Explore Categories',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 17),
                    Expanded(
                      child: GridView.count(
                        crossAxisCount: 3,
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 14,
                        childAspectRatio: 1.7,
                        children: [
                          category('Live TV', Icons.live_tv),
                          category('Movies', Icons.movie),
                          category('Series', Icons.tv),
                          category('Favorites', Icons.favorite),
                          category('Recently Watched', Icons.history),
                          category('Settings', Icons.settings),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget category(String name, IconData icon) {
    return Focus(
      child: Builder(
        builder: (context) {
          final focused = Focus.of(context).hasFocus;
          return InkWell(
            onTap: () {},
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                color: focused
                    ? const Color(0xFF1677E8)
                    : const Color(0xFF14223D),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: focused
                      ? Colors.white
                      : Colors.white12,
                  width: focused ? 2 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 29),
                  const SizedBox(height: 9),
                  Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
