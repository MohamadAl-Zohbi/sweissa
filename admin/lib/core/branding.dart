import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart';

/// The municipality logo the admin uploads in Settings (logo_url).
/// Loaded once at start; screens listen to [logo].
class Branding {
  static final logo = ValueNotifier<BrandImage?>(null);

  static Future<void> load() async {
    try {
      final row = await Supabase.instance.client
          .from('municipality_settings')
          .select('logo_url')
          .order('updated_at', ascending: false, nullsFirst: false)
          .limit(1)
          .maybeSingle();
      final url = '${row?['logo_url'] ?? ''}'.trim();
      if (url.isEmpty) {
        logo.value = null;
        return;
      }
      if (logo.value?.url == url) return; // same logo, already measured
      // show it at once, then trim the white border when measured
      logo.value = BrandImage(url);
      final m = await _contentBox(NetworkImage(url));
      if (m != null && logo.value?.url == url) {
        logo.value = BrandImage(url, m.$1, m.$2);
      }
    } catch (_) {
      // no logo -> the placeholder icon stays
    }
  }

  /// Part of the picture that is not (near) white, as fractions 0..1.
  /// Also returns width / height of the picture.
  static Future<(Rect, double)?> _contentBox(ImageProvider provider) async {
    final done = Completer<ui.Image?>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener l;
    l = ImageStreamListener(
      (info, _) {
        if (!done.isCompleted) done.complete(info.image.clone());
        stream.removeListener(l);
      },
      onError: (_, _) {
        if (!done.isCompleted) done.complete(null);
        stream.removeListener(l);
      },
    );
    stream.addListener(l);
    final img = await done.future;
    if (img == null) return null;
    try {
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      final w = img.width, h = img.height;
      var minX = w, minY = h, maxX = -1, maxY = -1;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final i = (y * w + x) * 4;
          final a = data.getUint8(i + 3);
          if (a < 20) continue; // transparent
          final r = data.getUint8(i), g = data.getUint8(i + 1);
          final b = data.getUint8(i + 2);
          if (r > 237 && g > 237 && b > 237) continue; // white
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
      if (maxX < 0) return null;
      return (
        Rect.fromLTRB(minX / w, minY / h, (maxX + 1) / w, (maxY + 1) / h),
        w / h,
      );
    } finally {
      img.dispose();
    }
  }
}

/// Logo address + the part of it to show (white border trimmed).
class BrandImage {
  final String url;
  final Rect crop; // fractions of the picture
  final double aspect; // width / height of the picture

  const BrandImage(
    this.url, [
    this.crop = const Rect.fromLTRB(0, 0, 1, 1),
    this.aspect = 1,
  ]);
}

/// The logo in a white rounded box with a gold edge; a town icon until the
/// admin uploads one (or if it fails to load).
class BrandLogo extends StatelessWidget {
  final double size;

  const BrandLogo({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final placeholder = Icon(
      Icons.account_balance,
      color: AppColors.primary,
      size: size * 0.55,
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: AppColors.accent, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: ValueListenableBuilder<BrandImage?>(
        valueListenable: Branding.logo,
        builder: (context, logo, _) => logo == null
            ? placeholder
            : Padding(
                padding: EdgeInsets.all(size * 0.05),
                child: _Cropped(logo: logo, placeholder: placeholder),
              ),
      ),
    );
  }
}

/// Shows only [BrandImage.crop] of the picture, scaled to fit.
class _Cropped extends StatelessWidget {
  final BrandImage logo;
  final Widget placeholder;

  const _Cropped({required this.logo, required this.placeholder});

  @override
  Widget build(BuildContext context) {
    final c = logo.crop;
    // Align with width/heightFactor keeps only the crop box; the
    // alignment slides the picture so the box starts at its edge.
    double align(double start, double size) =>
        size >= 1 ? 0 : 2 * start / (1 - size) - 1;
    return FittedBox(
      fit: BoxFit.contain,
      child: ClipRect(
        child: Align(
          alignment: Alignment(align(c.left, c.width), align(c.top, c.height)),
          widthFactor: c.width,
          heightFactor: c.height,
          child: Image.network(
            logo.url,
            width: 400,
            height: 400 / logo.aspect,
            fit: BoxFit.fill,
            errorBuilder: (_, _, _) => placeholder,
          ),
        ),
      ),
    );
  }
}
