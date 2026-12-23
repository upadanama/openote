import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, ScrollCacheExtent;
import 'package:flutter/widgets.dart';

/// A list that shows the row you are on.
///
/// Reported: with a long notebook, the section being worked in was somewhere
/// below the bottom of the navigator after every launch and every full screen,
/// and had to be found again.
///
/// The list goes to the row when it first appears, when it comes back from
/// being hidden, and when [row] changes. It then leaves the scrolling alone:
/// somebody reading further down the list is not pulled back, and nothing
/// moves when a row that can already be seen is picked. A list that gets
/// shorter keeps the row if it was showing it.
///
/// The row marks itself with a [KeepInSightRow].
class KeepInSight extends StatefulWidget {
  const KeepInSight({super.key, required this.row, required this.builder});

  /// What stands for the row you are on. Null when there is none.
  final String? row;

  /// Builds the list, which has to take both of these as they are given.
  final Widget Function(ScrollController list, ScrollCacheExtent? reach)
      builder;

  @override
  State<KeepInSight> createState() => _KeepInSightState();
}

class _KeepInSightState extends State<KeepInSight> {
  final _list = ScrollController();

  /// The marked row, while it is built.
  BuildContext? _row;

  /// Every row is built for one frame, so that one far down the list can be
  /// measured. A list only builds the rows near what it shows.
  bool _buildAll = false;

  bool _seeking = false;
  bool _shown = false;
  bool _moving = false;

  /// Whether the row can be seen, as of the last move or change of size.
  bool _inSight = false;

  /// The list was too short to reach the row: its notebook is still unfolding.
  bool _fellShort = false;

  double? _height;

  /// Where the list was when it was hidden. The window has another size in
  /// full screen, which can push a list off its end, so the place is taken up
  /// again once the list has the height it had.
  ({double offset, double height})? _left;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = Visibility.of(context);
    if (shown == _shown) return;
    _shown = shown;
    if (shown) {
      _seek();
    } else if (_list.hasClients) {
      final at = _list.position;
      _left = (offset: at.pixels, height: at.viewportDimension);
    }
  }

  @override
  void didUpdateWidget(KeepInSight old) {
    super.didUpdateWidget(old);
    if (old.row == widget.row) return;
    _left = null;
    _seek();
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  void _seek() {
    if (_seeking) return;
    _seeking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  void _look() {
    if (!mounted) return;
    final ready = _shown && widget.row != null && _list.hasClients;
    if (ready && _row == null && !_buildAll) {
      setState(() => _buildAll = true);
      WidgetsBinding.instance.addPostFrameCallback((_) => _look());
      return;
    }
    _seeking = false;
    if (ready) _bring();
    if (_buildAll) setState(() => _buildAll = false);
  }

  /// The furthest the list can be scrolled either way with the whole row
  /// showing, or null when the row is not in the list (its group is folded).
  ({double from, double to, double height})? _span() {
    final row = _row?.findRenderObject();
    if (row is! RenderBox || !row.hasSize) return null;
    final view = RenderAbstractViewport.maybeOf(row);
    if (view == null) return null;
    return (
      from: view.getOffsetToReveal(row, 1).offset,
      to: view.getOffsetToReveal(row, 0).offset,
      height: row.size.height,
    );
  }

  bool _shows(({double from, double to, double height}) span) =>
      _list.offset >= span.from - .5 && _list.offset <= span.to + .5;

  void _bring() {
    final left = _left;
    if (left != null && left.height == _list.position.viewportDimension) {
      _left = null;
      _jump(left.offset);
    }
    final span = _span();
    if (span == null) {
      _inSight = _fellShort = false;
      return;
    }
    if (!_shows(span)) {
      final now = _list.offset;
      // A row cut off by an edge is brought in from that edge. One that is
      // nowhere near goes to the middle, with its neighbours around it.
      _jump(now > span.to && now < span.to + span.height
          ? span.to
          : now < span.from && now > span.from - span.height
              ? span.from
              : (span.from + span.to) / 2);
    }
    _inSight = _shows(span);
    _fellShort = !_inSight;
  }

  void _jump(double offset) {
    final at = _list.position;
    final to = offset.clamp(at.minScrollExtent, at.maxScrollExtent).toDouble();
    if (to == at.pixels) return;
    _moving = true;
    at.jumpTo(to);
    _moving = false;
  }

  void _onSize(double height) {
    final resized = height != _height;
    _height = height;
    if (!_shown || !_list.hasClients) return;
    if (_fellShort || (resized && _inSight)) {
      _bring();
    } else {
      _noteSight();
    }
  }

  void _onScroll() {
    if (_moving || !_shown) return;
    _left = null;
    _fellShort = false;
    _noteSight();
  }

  void _noteSight() {
    final span = _span();
    _inSight = span != null && _shows(span);
  }

  @override
  Widget build(BuildContext context) => NotificationListener<Notification>(
        onNotification: (n) {
          // Depth 0 is this list. A name being typed in a row scrolls too.
          if (n is ScrollMetricsNotification && n.depth == 0) {
            _onSize(n.metrics.viewportDimension);
          } else if (n is ScrollUpdateNotification && n.depth == 0) {
            _onScroll();
          }
          return false;
        },
        child: widget.builder(
            _list, _buildAll ? const ScrollCacheExtent.pixels(1e9) : null),
      );
}

/// A row of a [KeepInSight] list. The [active] one is the row you are on.
class KeepInSightRow extends StatefulWidget {
  const KeepInSightRow({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<KeepInSightRow> createState() => _KeepInSightRowState();
}

class _KeepInSightRowState extends State<KeepInSightRow> {
  _KeepInSightState? _list;

  void _mark(bool active) {
    final list = _list;
    if (list == null) return;
    if (active) {
      list._row = context;
    } else if (identical(list._row, context)) {
      list._row = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _list = context.findAncestorStateOfType<_KeepInSightState>();
    _mark(widget.active);
  }

  @override
  void didUpdateWidget(KeepInSightRow old) {
    super.didUpdateWidget(old);
    _mark(widget.active);
  }

  @override
  void dispose() {
    _mark(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
