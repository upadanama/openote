import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/tokens.dart';

/// The buttons in the page's top right corner.
///
/// One of them out of full screen: the way in. In full screen there are three,
/// because everything else that could do these jobs is hidden: the pages, the
/// pens, and the way out.
class PageCorner extends StatelessWidget {
  const PageCorner({
    super.key,
    required this.fullScreen,
    required this.pensShown,
    required this.onFullScreen,
    required this.onPens,
    required this.onPages,
  });

  final bool fullScreen;
  final bool pensShown;
  final VoidCallback onFullScreen;
  final VoidCallback onPens;
  final VoidCallback onPages;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return Material(
      elevation: 1,
      color: context.surfaces.chrome,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OnoteRadius.md),
        side: BorderSide(color: context.surfaces.border),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (fullScreen) ...[
          IconButton(
            key: const ValueKey('full-screen-pages'),
            icon: const Icon(Icons.menu_book_outlined, size: OnoteIcon.md),
            tooltip: l.navShowPages,
            visualDensity: VisualDensity.compact,
            onPressed: onPages,
          ),
          IconButton(
            key: const ValueKey('full-screen-pens'),
            icon: const Icon(Icons.edit_outlined, size: OnoteIcon.md),
            tooltip: pensShown ? l.shellHidePens : l.shellShowPens,
            isSelected: pensShown,
            visualDensity: VisualDensity.compact,
            onPressed: onPens,
          ),
        ],
        IconButton(
          key: const ValueKey('full-screen-toggle'),
          icon: Icon(fullScreen ? Icons.close_fullscreen : Icons.open_in_full,
              size: OnoteIcon.md),
          tooltip: fullScreen ? l.shellExitFullScreen : l.shellFullScreen,
          visualDensity: VisualDensity.compact,
          onPressed: onFullScreen,
        ),
      ]),
    );
  }
}
