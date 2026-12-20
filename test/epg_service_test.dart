import 'package:flutter_test/flutter_test.dart';
import 'package:tv_premium/services/epg_service.dart';

void main() {
  group('EpgService', () {
    const xml = '''
<?xml version="1.0" encoding="UTF-8"?>
<tv>
  <channel id="news">
    <display-name>News Channel</display-name>
    <icon src="https://example.com/news.png"/>
  </channel>
  <programme start="20261218090000 +0100" stop="20261218100000 +0100" channel="news">
    <title>Morning News</title>
    <desc>Daily headlines</desc>
    <category>News</category>
  </programme>
  <programme start="20261218100000 +0100" stop="20261218110000 +0100" channel="news">
    <title>World Report</title>
  </programme>
</tv>
''';

    test('parses channel metadata and programme details', () {
      final guide = EpgService().parse(xml);
      expect(guide.channels['news']?.name, 'News Channel');
      expect(guide.channels['news']?.iconUrl, 'https://example.com/news.png');
      expect(guide.programmes['news'], hasLength(2));
      expect(guide.programmes['news']!.first.title, 'Morning News');
      expect(guide.programmes['news']!.first.description, 'Daily headlines');
      expect(guide.programmes['news']!.first.category, 'News');
    });

    test('normalizes XMLTV timezone offsets to UTC', () {
      final guide = EpgService().parse(xml);
      expect(
        guide.programmes['news']!.first.start,
        DateTime.utc(2026, 12, 18, 8),
      );
    });

    test('finds current and next programmes', () {
      final guide = EpgService().parse(xml);
      final now = DateTime.utc(2026, 12, 18, 8, 30);
      expect(guide.nowPlaying('news', now)?.title, 'Morning News');
      expect(guide.nextProgramme('news', now)?.title, 'World Report');
    });


    test('ignores impossible calendar dates instead of normalizing them', () {
      final guide = EpgService().parse(
        '<tv><programme channel="news" start="20261340090000 +0000" '
        'stop="20261340100000 +0000"><title>Impossible date</title>'
        '</programme></tv>',
      );
      expect(guide.programmes, isEmpty);
    });

    test('ignores invalid timezone offsets', () {
      final guide = EpgService().parse(
        '<tv><programme channel="news" start="20261218090000 +0160" '
        'stop="20261218100000 +0160"><title>Invalid offset</title>'
        '</programme></tv>',
      );
      expect(guide.programmes, isEmpty);
    });

    test('ignores programmes with malformed timestamps', () {
      final guide = EpgService().parse(
        '<tv><programme channel="news" start="bad" stop="bad">'
        '<title>Broken</title></programme></tv>',
      );
      expect(guide.programmes, isEmpty);
    });
  });
}
