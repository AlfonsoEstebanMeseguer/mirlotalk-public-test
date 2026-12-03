// The app's bottom sheet ("Cristal", docs/design/apple-redesign.md §1): it rises
// from the bottom edge and leaves the same way, follows the finger 1:1, resists
// with a rubber band above its full height, and on release decides from the
// PROJECTED resting point (momentum), handing the finger's velocity to the
// spring so there is no seam between dragging and animating. The dimming
// behind it tracks the sheet. Reduced motion: a short cross-fade.
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../theming/palette.dart';
import '../theming/tokens.dart';
import 'kit.dart' show AppIcons;
import 'motion.dart';

/// Shows [builder] in the app's sheet. Same options as `showModalBottomSheet`
/// that the app uses: [isScrollControlled] lets the content take the whole
/// height (otherwise at most 9/16 of it), [enableDrag] and [isDismissible]
/// control the gesture and the tap on the dimmed background.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool? showDragHandle,
  bool enableDrag = true,
  bool isDismissible = true,
}) {
  // Over everything, the tab bar included (a sheet is a modal task).
  final navigator = Navigator.of(context, rootNavigator: true);
  final localizations = MaterialLocalizations.of(context);
  return navigator.push(_AppSheetRoute<T>(
    builder: builder,
    capturedThemes: InheritedTheme.capture(from: context, to: navigator.context),
    isScrollControlled: isScrollControlled,
    // A grabber only where grabbing does something.
    showDragHandle: showDragHandle ?? (enableDrag && isDismissible),
    enableDrag: enableDrag,
    isDismissible: isDismissible,
    still: reduceMotion(context),
    barrierLabel: localizations.scrimLabel,
    barrierColorValue: Theme.of(context).bottomSheetTheme.modalBarrierColor ?? Colors.black54,
  ));
}

class _AppSheetRoute<T> extends PopupRoute<T> {
  _AppSheetRoute({
    required this.builder,
    required this.capturedThemes,
    required this.isScrollControlled,
    required this.showDragHandle,
    required this.enableDrag,
    required this.isDismissible,
    required this.still,
    required this.barrierLabel,
    required this.barrierColorValue,
  });

  final WidgetBuilder builder;
  final CapturedThemes capturedThemes;
  final bool isScrollControlled;
  final bool showDragHandle;
  final bool enableDrag;
  final bool isDismissible;

  /// Reduced motion when the sheet was opened: fade instead of slide + spring.
  final bool still;
  final Color barrierColorValue;

  /// The release velocity (fraction of the sheet's height per second) that the
  /// next pop hands to the closing spring; 0 for a pop that was not a flick.
  double _popVelocity = 0;

  /// The route's own animation, which the drag moves directly.
  AnimationController get _dragged => controller!;

  @override
  final String? barrierLabel;

  @override
  Color? get barrierColor => barrierColorValue;

  @override
  bool get barrierDismissible => isDismissible;

  @override
  Duration get transitionDuration => still ? AppMotion.fade : const Duration(milliseconds: 400);

  @override
  TickerFuture didPush() {
    final future = super.didPush();
    if (still) return future;
    // Replace the linear forward with a spring from wherever the sheet is.
    return controller!.animateWith(SpringSimulation(AppSprings.standard, controller!.value, 1, 0));
  }

  @override
  bool didPop(T? result) {
    final popped = super.didPop(result);
    if (!still) {
      // Leave along the same path, carrying the finger's velocity (if any).
      controller!.animateBackWith(SpringSimulation(AppSprings.standard, controller!.value, 0, _popVelocity));
    }
    return popped;
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final content = MediaQuery.removePadding(
      context: context,
      removeTop: true,
      child: _SheetFrame(route: this, child: Builder(builder: builder)),
    );
    return capturedThemes.wrap(content);
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (still) return FadeTransition(opacity: animation, child: child);
    return child; // _SheetFrame positions itself from the animation
  }
}

/// Lays the sheet out at the bottom, moves it with the route's animation and
/// handles the drag.
class _SheetFrame extends StatefulWidget {
  const _SheetFrame({required this.route, required this.child});
  final _AppSheetRoute<dynamic> route;
  final Widget child;

  @override
  State<_SheetFrame> createState() => _SheetFrameState();
}

class _SheetFrameState extends State<_SheetFrame> with SingleTickerProviderStateMixin {
  final _sheetKey = GlobalKey();

  /// Rubber-banded stretch above the full height, in px (negative = up).
  late final AnimationController _stretch = AnimationController.unbounded(vsync: this);

  /// Raw upward drag beyond the top, before the rubber band is applied.
  double _overDrag = 0;

  AnimationController get _route => widget.route._dragged;

  double get _height => (_sheetKey.currentContext?.findRenderObject() as RenderBox?)?.size.height ?? 1;

  bool get _canDrag => widget.route.enableDrag && !widget.route.still;

  /// False once the sheet is closing or covered: a drag still under way must
  /// then leave the route alone (popping would close the page beneath).
  bool get _live => widget.route.isCurrent;

  @override
  void dispose() {
    _stretch.dispose();
    super.dispose();
  }

  void _dragStart(DragStartDetails _) {
    if (!_live) return;
    _route.stop();
    _stretch.stop();
    _overDrag = -_stretch.value; // keep any stretch still springing back
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (!_live) return;
    final dy = details.primaryDelta ?? 0;
    final height = _height;
    if (_overDrag > 0 || (_route.value >= 1 && dy < 0)) {
      // Above the full height: resist instead of a hard stop.
      _overDrag = (_overDrag - dy).clamp(0, double.infinity);
      _stretch.value = -rubberband(_overDrag, height);
      return;
    }
    // Content and finger move together (1:1).
    _route.value = (_route.value - dy / height).clamp(0, 1);
  }

  void _dragEnd(DragEndDetails details) {
    if (!_live) return;
    final velocity = details.velocity.pixelsPerSecond.dy; // px/s, + is down
    final height = _height;
    if (_stretch.value != 0) {
      _overDrag = 0;
      _stretch.animateWith(SpringSimulation(AppSprings.momentum, _stretch.value, 0, velocity));
    }
    // Decide from where the flick is going, not from where it was let go.
    final offset = (1 - _route.value) * height;
    final projected = offset + projectMomentum(velocity);
    final normalized = -velocity / height; // the controller runs 0..1 upwards
    if (widget.route.isDismissible && projected > height / 2) {
      widget.route._popVelocity = normalized;
      Navigator.of(context).pop();
    } else {
      // Back to full height; it was thrown, so a touch of overshoot is right.
      _route.animateWith(SpringSimulation(AppSprings.momentum, _route.value, 1, normalized));
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).bottomSheetTheme;
    final media = MediaQuery.of(context);
    // Never under the status bar: the grabber and the close button stay in
    // sight, and there is always a strip of background to tap (D-087).
    final maxHeight = widget.route.isScrollControlled ? media.size.height - media.padding.top - 12 : media.size.height * 9 / 16;
    final l10n = MaterialLocalizations.of(context);
    final sheet = Material(
      key: _sheetKey,
      color: theme.modalBackgroundColor ?? palette.surface,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: theme.shape ?? const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheet))),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.route.showDragHandle || widget.route.isDismissible)
          SizedBox(
            height: 40,
            child: Stack(children: [
              if (widget.route.showDragHandle)
                Positioned.fill(
                  child: Semantics(
                    label: widget.route.isDismissible ? l10n.modalBarrierDismissLabel : null,
                    button: widget.route.isDismissible,
                    onTap: widget.route.isDismissible ? () => Navigator.of(context).maybePop() : null,
                    child: Center(
                      child: Container(width: 36, height: 5, decoration: BoxDecoration(color: theme.dragHandleColor ?? palette.overlay, borderRadius: BorderRadius.circular(3))),
                    ),
                  ),
                ),
              // Every sheet that can be closed says so with a button: a drag
              // or a tap outside is not obvious to everyone (D-087).
              if (widget.route.isDismissible)
                PositionedDirectional(
                  end: 6,
                  top: 4,
                  child: IconButton(
                    key: const Key('sheet-close'),
                    tooltip: l10n.closeButtonTooltip,
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    style: IconButton.styleFrom(backgroundColor: palette.surfaceMuted, foregroundColor: palette.textSecondary),
                    icon: const Icon(AppIcons.close),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
            ]),
          ),
        Flexible(child: widget.child),
      ]),
    );
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: 640),
        child: GestureDetector(
          onVerticalDragStart: _canDrag ? _dragStart : null,
          onVerticalDragUpdate: _canDrag ? _dragUpdate : null,
          onVerticalDragEnd: _canDrag ? _dragEnd : null,
          child: AnimatedBuilder(
            animation: Listenable.merge([widget.route.animation, _stretch]),
            child: sheet,
            builder: (context, child) {
              if (widget.route.still) return child!;
              final shown = widget.route.animation!.value;
              // A stretched sheet grows from the bottom (its surface follows),
              // so no gap opens under it.
              final stretch = -_stretch.value;
              return FractionalTranslation(
                translation: Offset(0, 1 - shown),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Flexible(child: child!),
                  if (stretch > 0) ColoredBox(color: theme.modalBackgroundColor ?? palette.surface, child: SizedBox(height: stretch)),
                ]),
              );
            },
          ),
        ),
      ),
    );
  }
}
