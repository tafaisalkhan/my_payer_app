import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

class DailyMosqueImage {
  final ImageProvider image;
  final String? credit;

  const DailyMosqueImage(this.image, this.credit);
}

final dailyMosqueImageProvider = FutureProvider<DailyMosqueImage>((ref) async {
  const fallback = DailyMosqueImage(
    AssetImage('assets/images/mosque_hero.jpg'),
    null,
  );
  if (kIsWeb) return fallback;

  final now = DateTime.now();
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final refreshTimer = Timer(tomorrow.difference(now), ref.invalidateSelf);
  ref.onDispose(refreshTimer.cancel);

  final dayKey = '${now.year}${now.month.toString().padLeft(2, '0')}'
      '${now.day.toString().padLeft(2, '0')}';
  final dayNumber =
      DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/
          Duration.millisecondsPerDay;

  try {
    final directory = await getApplicationSupportDirectory();
    final imageFile = File(path.join(directory.path, 'mosque_day_$dayKey.jpg'));
    final creditFile =
        File(path.join(directory.path, 'mosque_day_$dayKey.txt'));
    if (await imageFile.exists() && await imageFile.length() > 0) {
      return DailyMosqueImage(
        FileImage(imageFile),
        await creditFile.exists() ? await creditFile.readAsString() : null,
      );
    }

    final client = HttpClient()
      ..userAgent = 'MyNamazScheduler/1.0 (daily mosque photo)';
    try {
      // Curated mosque photos on images.unsplash.com (verified reachable CDN)
      const mosqueUrls = <String>[
        'https://images.unsplash.com/photo-1564769625905-50e93615e769?w=1200&q=80',
        'https://images.unsplash.com/photo-1542816417-0983c9c9ad53?w=1200&q=80',
        'https://images.unsplash.com/photo-1591604129939-f1efa4d9f7fa?w=1200&q=80',
        'https://images.unsplash.com/photo-1519817650390-64a93db51149?w=1200&q=80',
        'https://images.unsplash.com/photo-1584551246679-0daf3d275d0f?w=1200&q=80',
      ];
      final photoUrl = Uri.parse(mosqueUrls[dayNumber % mosqueUrls.length]);
      final response = await (await client
              .getUrl(photoUrl)
              .timeout(const Duration(seconds: 12)))
          .close()
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Daily mosque image returned ${response.statusCode}');
      }
      final bytes = await consolidateHttpClientResponseBytes(response);
      if (bytes.isEmpty) {
        throw const HttpException('Daily mosque image was empty');
      }
      await imageFile.writeAsBytes(bytes, flush: true);
      const creditText = 'Photo via Unsplash';
      await creditFile.writeAsString(creditText, flush: true);
      return DailyMosqueImage(FileImage(imageFile), creditText);
    } finally {
      client.close(force: true);
    }
  } catch (e) {
    debugPrint('Could not refresh daily mosque photo: $e');
    return fallback;
  }
});
