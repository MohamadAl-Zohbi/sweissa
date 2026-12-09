import 'package:flutter/material.dart';

import '../core/app_theme.dart';

/// Cover image with a placeholder when the URL is missing or fails to load.
class NewsImage extends StatelessWidget {
  final String? url;

  const NewsImage({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    // Brand gradient, so news without a photo still looks finished.
    final placeholder = Container(
      decoration: const BoxDecoration(gradient: AppColors.heroGradient),
      alignment: Alignment.center,
      child: Icon(
        Icons.newspaper_rounded,
        size: 64,
        color: Colors.white.withValues(alpha: 0.35),
      ),
    );

    if (url == null) return placeholder;

    return Image.network(
      url!,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, _, _) => placeholder,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : Stack(
              fit: StackFit.expand,
              children: [
                placeholder,
                const Center(child: CircularProgressIndicator()),
              ],
            ),
    );
  }
}
