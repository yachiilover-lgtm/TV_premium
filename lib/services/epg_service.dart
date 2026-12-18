import 'dart:collection';
import 'dart:io' show HttpException;

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

/// A single programme from an XMLTV guide.
class EpgProgramme {
  const EpgProgramme({
    required this.channelId,
    required this.title,
    required this.start,
    required this.stop,
    this.description = '',
    this.category = '',
  });

  final String channelId;
  final String title;
  final DateTime start;
  final DateTime stop;
  final String description;
  final String category;

  bool isAiringAt(DateTime time) =>
      !time.isBefore(start) && time.isBefore(stop);
}

/// Channel metadata declared in an XMLTV document.
class EpgChannel {
  const EpgChannel({
    required this.id,
    required this.name,
    this.iconUrl,
  });

  final String id;
  final String name;
  final String? iconUrl;
}

/// Downloads and parses XMLTV documents. All programme times are normalized
/// to UTC so callers can compare them with DateTime.now().toUtc().
class EpgService {
  EpgService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<EpgGuide> loadFromUrl(
    String sourceUrl, {
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final uri = Uri.tryParse(sourceUrl);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const FormatException('Invalid XMLTV URL.');
    }

    final response = await _client.get(uri).timeout(timeout);
    if (response.statusCode != 200) {
      throw HttpException(
        'XMLTV source returned HTTP ${response.statusCode}.',
      );
    }
    return parse(response.body);
  }

  EpgGuide parse(String xmlText) {
    final document = XmlDocument.parse(xmlText);
    final channels = <String, EpgChannel>{};
    final programmes = <String, List<EpgProgramme>>{};

    for (final element in document.findAllElements('channel')) {
      final id = element.getAttribute('id')?.trim() ?? '';
      if (id.isEmpty) continue;
      final name = element
              .findElements('display-name')
              .map((node) => node.innerText.trim())
              .firstWhere((value) => value.isNotEmpty, orElse: () => id);
      final icon = element.findElements('icon').firstOrNull
          ?.getAttribute('src');
      channels[id] = EpgChannel(id: id, name: name, iconUrl: icon);
    }

    for (final element in document.findAllElements('programme')) {
      final channelId = element.getAttribute('channel')?.trim() ?? '';
      final title = element.findElements('title').firstOrNull?.innerText.trim() ?? '';
      final startValue = element.getAttribute('start');
      final stopValue = element.getAttribute('stop');
      if (channelId.isEmpty ||
          title.isEmpty ||
          startValue == null ||
          stopValue == null) {
        continue;
      }

      try {
        final start = _parseXmltvDate(startValue);
        final stop = _parseXmltvDate(stopValue);
        if (!stop.isAfter(start)) continue;
        final description =
            element.findElements('desc').firstOrNull?.innerText.trim() ?? '';
        final category =
            element.findElements('category').firstOrNull?.innerText.trim() ?? '';
        programmes.putIfAbsent(channelId, () => <EpgProgramme>[]).add(
              EpgProgramme(
                channelId: channelId,
                title: title,
                start: start,
                stop: stop,
                description: description,
                category: category,
              ),
            );
      } on FormatException {
        // Ignore malformed programme timestamps without rejecting the guide.
      }
    }

    for (final items in programmes.values) {
      items.sort((a, b) => a.start.compareTo(b.start));
    }
    return EpgGuide(channels: channels, programmes: programmes);
  }

  DateTime _parseXmltvDate(String value) {
    final match = RegExp(
      r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})(?:\s*([+-])(\d{2})(\d{2}))?$',
    ).firstMatch(value.trim());
    if (match == null) {
      throw FormatException('Invalid XMLTV date: $value');
    }

    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    final second = int.parse(match.group(6)!);
    final wallTime = DateTime.utc(year, month, day, hour, minute, second);

    // DateTime.utc normalizes out-of-range values (for example, day 32).
    // Reject invalid XMLTV calendar/time fields instead of silently shifting
    // programme times into another day or month.
    if (wallTime.year != year ||
        wallTime.month != month ||
        wallTime.day != day ||
        wallTime.hour != hour ||
        wallTime.minute != minute ||
        wallTime.second != second) {
      throw FormatException('Invalid XMLTV date: $value');
    }

    final sign = match.group(7);
    if (sign == null) return wallTime;
    final offsetHours = int.parse(match.group(8)!);
    final offsetMinutes = int.parse(match.group(9)!);
    if (offsetHours > 23 || offsetMinutes > 59) {
      throw FormatException('Invalid XMLTV timezone offset: $value');
    }
    final offset = Duration(hours: offsetHours, minutes: offsetMinutes);
    return sign == '+' ? wallTime.subtract(offset) : wallTime.add(offset);
  }

  void dispose() => _client.close();
}

class EpgGuide {
  const EpgGuide({required this.channels, required this.programmes});

  final Map<String, EpgChannel> channels;
  final Map<String, List<EpgProgramme>> programmes;

  EpgProgramme? nowPlaying(String channelId, DateTime time) {
    final items = programmes[channelId];
    if (items == null) return null;
    for (final item in items) {
      if (item.isAiringAt(time)) return item;
      if (item.start.isAfter(time)) break;
    }
    return null;
  }

  EpgProgramme? nextProgramme(String channelId, DateTime time) {
    final items = programmes[channelId];
    if (items == null) return null;
    for (final item in items) {
      if (item.start.isAfter(time)) return item;
    }
    return null;
  }
}
