import 'package:flutter/material.dart';

/// Cover image with a placeholder when the URL is missing or fails to load.
class NewsImage extends StatelessWidget {
  final String? url;

  const NewsImage({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        Icons.newspaper,
        size: 64,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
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
