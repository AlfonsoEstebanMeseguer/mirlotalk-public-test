// "Cristal" building blocks shared by every screen (docs/design/apple-redesign.md):
// glass for floating chrome only (solid with "Increase contrast"), pressable
// cards, grouped lists, the large-title page with its scroll-edge bar, the
// question card, level badges, the segmented control with a sliding thumb and
// the four kinds of feedback. Screens compose these; they do not restyle them.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../domain/exam/models.dart' show Level, LevelCode;
import '../theming/appearance.dart';
import '../theming/palette.dart';
import '../theming/tokens.dart';
import 'motion.dart';

/// Frosted surface for the dock, the tab bar, the scroll-edge bar and toasts:
/// a blur that also lifts the saturation of what is behind, so the colour of
/// the content shows through ("vibrancy"). Bigger surfaces pass a bigger
/// [blur]. With "Increase contrast" it is a solid fill with a defined edge.
/// Content on it stays opaque; never put a Glass on another Glass.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = AppRadii.sheet, this.padding = EdgeInsets.zero, this.blur = 24, this.shadow = true});
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double blur;

  /// Floating chrome casts a soft shadow; a bar glued to an edge does not.
  final bool shadow;

  /// Raises saturation by 1.8 (luminance-preserving), applied before the blur.
  static const _saturate = ui.ColorFilter.matrix([
    0.2126 * -0.8 + 1.8, 0.7152 * -0.8, 0.0722 * -0.8, 0, 0, //
    0.2126 * -0.8, 0.7152 * -0.8 + 1.8, 0.0722 * -0.8, 0, 0, //
    0.2126 * -0.8, 0.7152 * -0.8, 0.0722 * -0.8 + 1.8, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final spec = context.styleSpec;
    final solid = MediaQuery.maybeHighContrastOf(context) ?? false;
    // Neumorphism and Minimal draw opaque chrome (raised / outlined); Glass
    // blurs harder behind a bright rim. Cristal keeps the vibrant blur below.
    if (!solid && spec.style != AppStyle.cristal) {
      final decoration = spec.chrome(palette, radius, shadow: shadow);
      final body = DecoratedBox(decoration: decoration, child: Padding(padding: padding, child: child));
      if (spec.style != AppStyle.glass) return body;
      final corners = BorderRadius.circular(spec.chromeRadius(radius));
      return DecoratedBox(
        decoration: BoxDecoration(borderRadius: corners, boxShadow: decoration.boxShadow),
        child: ClipRRect(
          borderRadius: corners,
          child: BackdropFilter(
            filter: ui.ImageFilter.compose(outer: ui.ImageFilter.blur(sigmaX: blur * 1.4, sigmaY: blur * 1.4), inner: _saturate),
            child: DecoratedBox(decoration: decoration.copyWith(boxShadow: const []), child: Padding(padding: padding, child: child)),
          ),
        ),
      );
    }
    final corners = BorderRadius.circular(radius);
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: solid ? palette.surface : palette.glass,
        borderRadius: corners,
        border: Border.all(color: palette.glassEdge, width: solid ? 1 : 0.5),
      ),
      child: Padding(padding: padding, child: child),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: shadow ? [BoxShadow(color: palette.shadow, blurRadius: blur, offset: Offset(0, blur / 3))] : null,
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: solid
            ? surface
            : BackdropFilter(filter: ui.ImageFilter.compose(outer: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur), inner: _saturate), child: surface),
      ),
    );
  }
}

/// A filled card (white on the grouped background, radius 16, no border).
/// Tappable cards answer the finger at once ([Pressable]), not on release.
class Tile extends StatelessWidget {
  const Tile({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color, this.border});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final spec = context.styleSpec;
    final corners = BorderRadius.circular(spec.cardRadius);
    final Widget card;
    if (spec.style == AppStyle.cristal) {
      card = Material(
        color: color ?? palette.surface,
        shape: RoundedRectangleBorder(borderRadius: corners, side: border == null ? BorderSide.none : BorderSide(color: border!, width: 2)),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      );
    } else {
      // The style draws the surface (shadows, border, frost); Material only
      // carries the ink and clips the content to the corners.
      card = spec.frost(
        radius: spec.cardRadius,
        child: DecoratedBox(
          decoration: spec.card(palette, color: color, border: border),
          child: Material(
            type: MaterialType.transparency,
            shape: RoundedRectangleBorder(borderRadius: corners),
            clipBehavior: Clip.antiAlias,
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
    }
    return onTap == null ? card : Pressable(onTap: onTap, pressedScale: 0.98, child: card);
  }
}

/// Placeholder cards while a list loads: the screen keeps its layout instead
/// of a centred spinner that jumps away when the data lands. Static (no
/// shimmer), so it costs nothing and "Reduce motion" has nothing to stop.
/// Screen readers hear [label] once instead of each grey bar.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, required this.label, this.count = 3});

  /// Spoken by screen readers, e.g. `l10n.loadingLabel`.
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget bar(double widthFactor) => FractionallySizedBox(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: widthFactor,
          child: Container(height: 12, decoration: BoxDecoration(color: palette.surfaceMuted, borderRadius: BorderRadius.circular(6))),
        );
    return Semantics(
      label: label,
      liveRegion: true,
      child: ExcludeSemantics(
        child: Column(children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Tile(
                child: Row(children: [
                  Container(width: 40, height: 40, decoration: BoxDecoration(color: palette.surfaceMuted, shape: BoxShape.circle)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      bar(0.6),
                      const SizedBox(height: 10),
                      bar(0.35),
                    ]),
                  ),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

/// "PARTE 2 DE 4", "TU OFERTA": uppercase, tracked.
class Overline extends StatelessWidget {
  const Overline(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), style: AppType.overline.copyWith(color: color ?? context.palette.textSecondary));
}

/// Screen title (Large Title), optionally with a greeting above.
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.title, {super.key, this.above});
  final String title;
  final String? above;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (above != null) Text(above!, style: AppType.body.copyWith(color: palette.textSecondary)),
      Text(title, style: AppType.largeTitle.copyWith(color: palette.textPrimary)),
    ]);
  }
}

/// "C1" on its soft level colour; the code is always written (never colour only).
class LevelBadge extends StatelessWidget {
  const LevelBadge(this.level, {super.key, this.size = 14});
  final Level level;
  final double size;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size * 0.55, vertical: size * 0.3),
      decoration: BoxDecoration(color: palette.levelSoft(level), borderRadius: BorderRadius.circular(AppRadii.chip)),
      child: Text(level.code, style: AppType.headline.copyWith(fontSize: size, height: 1.1, fontWeight: FontWeight.w700, color: palette.level(level))),
    );
  }
}

/// Coloured dot + text ("Your mic is open", "Ready").
class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.text, required this.color, this.style});
  final String text;
  final Color color;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Flexible(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: (style ?? AppType.headline).copyWith(color: color))),
      ]);
}

/// One option of a segmented control: its [value], its [label] and an optional
/// colour [dot].
class SegmentItem<T> {
  const SegmentItem(this.value, this.label, {this.dot, this.key});
  final T value;
  final String label;

  /// A small colour dot before the label (level colours).
  final Color? dot;
  final Key? key;
}

/// Segmented control (iOS style): a sunken track and a raised thumb that slides
/// to the selected segment with a spring, from wherever it is (so a quick
/// second tap redirects it mid-way). The thumb can also be dragged across the
/// segments, with the selection following the finger. Equal widths.
class AppSegmented<T> extends StatefulWidget {
  const AppSegmented({super.key, required this.items, required this.selected, required this.onChanged, this.height = 44});
  final List<SegmentItem<T>> items;
  final T selected;
  final ValueChanged<T>? onChanged;
  final double height;

  @override
  State<AppSegmented<T>> createState() => _AppSegmentedState<T>();
}

class _AppSegmentedState<T> extends State<AppSegmented<T>> {
  static const _inset = 2.0;

  int get _index => widget.items.indexWhere((it) => it.value == widget.selected).clamp(0, widget.items.length - 1);

  /// The segment under the finger while the thumb is dragged: only the thumb
  /// follows it; the choice is committed once, when the finger lifts (a theme
  /// or language change is not cheap enough to fire per segment crossed).
  int? _dragIndex;

  void _dragTo(double dx, double width, double segment) {
    // Right-to-left: the first segment is on the right (D-103).
    final fromStart = Directionality.of(context) == TextDirection.rtl ? width - dx : dx;
    final index = ((fromStart - _inset) / segment).floor().clamp(0, widget.items.length - 1);
    if (index != _dragIndex) setState(() => _dragIndex = index);
  }

  void _dragEnd() {
    final index = _dragIndex;
    setState(() => _dragIndex = null);
    if (index != null && widget.items[index].value != widget.selected) widget.onChanged?.call(widget.items[index].value);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final count = widget.items.length;
    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth;
      final segment = (width - _inset * 2) / count;
      final shown = _dragIndex ?? _index;
      return GestureDetector(
        onHorizontalDragUpdate: widget.onChanged == null ? null : (d) => _dragTo(d.localPosition.dx, width, segment),
        onHorizontalDragEnd: widget.onChanged == null ? null : (_) => _dragEnd(),
        onHorizontalDragCancel: widget.onChanged == null ? null : () => setState(() => _dragIndex = null),
        child: Container(
          height: widget.height,
          padding: const EdgeInsets.all(_inset),
          decoration: context.styleSpec.segmentTrack(palette),
          child: Stack(children: [
            SpringValue(
              value: shown.toDouble(),
              spring: AppSprings.snappy,
              builder: (context, at, _) => PositionedDirectional(
                start: at * segment,
                top: 0,
                bottom: 0,
                width: segment,
                child: DecoratedBox(decoration: context.styleSpec.segmentThumb(palette)),
              ),
            ),
            Row(children: [
              for (final it in widget.items)
                Expanded(
                  child: Semantics(
                    selected: it.value == widget.selected,
                    button: true,
                    child: GestureDetector(
                      key: it.key,
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onChanged == null ? null : () => widget.onChanged!(it.value),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (it.dot != null) ...[
                                Container(width: 8, height: 8, decoration: BoxDecoration(color: it.dot, shape: BoxShape.circle)),
                                const SizedBox(width: 6),
                              ],
                              Text(it.label,
                                  style: AppType.subhead.copyWith(
                                      fontWeight: it.value == widget.selected ? FontWeight.w600 : FontWeight.w500,
                                      color: it.value == widget.selected ? context.styleSpec.segmentSelectedText(palette) : palette.textSecondary)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
      );
    });
  }
}

/// The question card: a thick "paper" surface with the examiner's words in
/// serif. It reads as the thickest thing on screen (deeper shadow than a
/// card) and the serif voice sets it apart, so the eye goes there.
class PaperCard extends StatelessWidget {
  const PaperCard({
    super.key,
    required this.child,
    this.label,
    this.icon,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(20, 16, 20, 20),
  });
  final Widget child;
  final String? label;
  final IconData? icon;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final spec = context.styleSpec;
    return spec.frost(
      radius: spec.cardRadius,
      child: Container(
      padding: padding,
      decoration: spec.paper(palette),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (label != null || trailing != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              if (icon != null) ...[Icon(icon, size: 16, color: palette.paperLabel), const SizedBox(width: 8)],
              if (label != null) Expanded(child: Overline(label!, color: palette.paperLabel)) else const Spacer(),
              ?trailing,
            ]),
          ),
        DefaultTextStyle.merge(style: AppType.question.copyWith(color: palette.onPaper), child: child),
      ]),
    ),
    );
  }
}

/// Round icon button on a sunken fill (close, eye, mic); shrinks under the finger.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, required this.onPressed, this.tooltip, this.size = 48, this.color, this.background});
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final Color? color;
  final Color? background;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final button = Pressable(
      onTap: onPressed,
      pressedScale: 0.9,
      child: DecoratedBox(
        decoration: context.styleSpec.roundButton(palette, background ?? palette.surfaceMuted),
        child: SizedBox.square(dimension: size, child: Icon(icon, size: size * 0.46, color: color ?? palette.textPrimary)),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// Five bars that move while the examiner speaks (orb / hidden text).
class VoiceBars extends StatefulWidget {
  const VoiceBars({super.key, required this.active, required this.color, this.height = 18, this.bars = 5});
  final bool active;
  final Color color;
  final double height;
  final int bars;
  @override
  State<VoiceBars> createState() => _VoiceBarsState();
}

class _VoiceBarsState extends State<VoiceBars> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(VoiceBars old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Animates while [VoiceBars.active], unless the system asks for reduced motion.
  void _sync() {
    final reduce = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    if (widget.active && !reduce) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, _) => CustomPaint(
            size: Size(widget.bars * 6.0, widget.height),
            painter: _Bars(widget.active ? _controller.value : -1, widget.color, widget.bars),
          ),
        ),
      );
}

class _Bars extends CustomPainter {
  _Bars(this.t, this.color, this.n);
  final double t;
  final Color color;
  final int n;
  static const _shape = [0.45, 0.8, 1.0, 0.7, 0.4, 0.85, 0.55];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final gap = size.width / n;
    for (var i = 0; i < n; i++) {
      var height = _shape[i % _shape.length];
      if (t >= 0) height *= 0.55 + 0.45 * (0.5 + 0.5 * _wave(t * 2 + i * 0.27));
      final x = gap * (i + 0.5);
      final half = size.height * height / 2;
      canvas.drawLine(Offset(x, size.height / 2 - half), Offset(x, size.height / 2 + half), paint);
    }
  }

  /// A triangle wave in -1..1 with period 1 at [phase].
  static double _wave(double phase) {
    final fraction = phase % 1.0;
    return fraction < 0.5 ? (fraction * 4 - 1) : (3 - fraction * 4);
  }

  @override
  bool shouldRepaint(_Bars old) => old.t != t || old.color != color;
}

/// The small header above a group of rows or a control (iOS section header).
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(16, 26, 16, 8), child: Overline(text));
}

/// The coloured rounded square behind a Settings row's icon, as on iOS: the
/// colour tells the rows apart at a glance; the glyph is white.
class SettingsIcon extends StatelessWidget {
  const SettingsIcon(this.icon, this.color, {super.key});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(7.5)),
        child: Icon(icon, size: 18, color: Colors.white),
      );
}

/// An iOS inset grouped section, like the iPhone's Settings (2026-12-05,
/// Alfonso's reference): the rows on one rounded card over the grouped
/// background, hairline separators indented past the leading icon, a
/// [SectionHeader] or, without one, a small gap above, an optional [footer]
/// below. Proximity does the grouping; no boxes inside boxes.
class GroupedSection extends StatelessWidget {
  const GroupedSection({super.key, this.header, this.footer, required this.children, this.dividerIndent = 60});
  final String? header;
  final String? footer;
  final List<Widget> children;
  final double dividerIndent;

  /// The space above a section without a header.
  static const gap = 22.0;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (header != null) SectionHeader(header!) else const SizedBox(height: gap),
      Tile(
        padding: EdgeInsets.zero,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, row) in children.indexed) ...[
            if (i > 0) Divider(height: 0.5, thickness: 0.5, indent: dividerIndent, color: palette.border),
            row,
          ],
        ]),
      ),
      if (footer != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(footer!, style: AppType.footnote.copyWith(color: palette.textSecondary)),
        ),
    ]);
  }
}

/// A tab page. Since D-086 the [title] is not drawn (Alfonso: no window
/// titles); screen readers still get it as a header. [above] (a greeting) and
/// [trailing] (a level picker, a button) share the top row. Once the content
/// scrolls, a translucent bar materialises under the status bar: a
/// scroll-edge effect instead of a divider. The end leaves room for the
/// floating tab bar.
class LargeTitleList extends StatefulWidget {
  const LargeTitleList({super.key, required this.title, required this.children, this.above, this.trailing, this.onRefresh});
  final String title;
  final String? above;
  final Widget? trailing;
  final List<Widget> children;

  /// Pull to refresh, when the page has something to reload.
  final RefreshCallback? onRefresh;

  @override
  State<LargeTitleList> createState() => _LargeTitleListState();
}

class _LargeTitleListState extends State<LargeTitleList> {
  /// Only the bar listens: crossing the threshold does not rebuild the page.
  final _scrolled = ValueNotifier(false);

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0) _scrolled.value = n.metrics.pixels > 44;
    return false;
  }

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    Widget list = ListView(
      padding: EdgeInsets.fromLTRB(AppSpace.screen, top + 12, AppSpace.screen, 120),
      children: [
        // No visible title on the tabs (D-086): screen readers still get it.
        Semantics(header: true, label: widget.title, child: const SizedBox.shrink()),
        if (widget.above != null || widget.trailing != null)
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: widget.above == null
                  ? const SizedBox.shrink()
                  : Text(widget.above!, style: AppType.body.copyWith(color: context.palette.textSecondary)),
            ),
            ?widget.trailing,
          ]),
        ...widget.children,
      ],
    );
    if (widget.onRefresh != null) list = RefreshIndicator(edgeOffset: top, onRefresh: widget.onRefresh!, child: list);
    return Scaffold(
      body: Stack(children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: SafeArea(top: false, bottom: false, child: list),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ValueListenableBuilder(
            valueListenable: _scrolled,
            builder: (context, scrolled, _) => ScrollEdgeBar(visible: scrolled),
          ),
        ),
      ]),
    );
  }
}

/// The translucent bar of [LargeTitleList]: it fades in on a spring when
/// [visible] and leaves the same way (the blur stays constant, only the alpha
/// moves). It only covers the status bar: there is no title to show.
class ScrollEdgeBar extends StatelessWidget {
  const ScrollEdgeBar({super.key, required this.visible});
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        child: SpringValue(
          value: visible ? 1 : 0,
          builder: (context, t, child) {
            final shown = t.clamp(0.0, 1.0);
            return shown <= 0.001 ? SizedBox(height: top) : Opacity(opacity: shown, child: child);
          },
          child: Glass(
            radius: 0,
            blur: 20,
            shadow: false,
            // Only the status bar: the tabs carry no title (D-086).
            child: SizedBox(height: top),
          ),
        ),
      ),
    );
  }
}

/// The four kinds of feedback: an ongoing [status], a [done] action, a
/// [warning] before a problem and an [error]. Each has its own icon, so colour
/// is never the only signal.
enum FeedbackKind { status, done, warning, error }

/// A floating toast for [text] of [kind]. It needs no context: the icon takes
/// its colour where the toast is shown, so it can be built after an async gap
/// (with a messenger captured before it).
SnackBar feedbackSnackBar(String text, {FeedbackKind kind = FeedbackKind.status}) => SnackBar(
      content: Row(children: [
        Builder(builder: (context) {
          final palette = context.palette;
          final (icon, color) = switch (kind) {
            FeedbackKind.status => (AppIcons.clock, palette.link),
            FeedbackKind.done => (AppIcons.checkCircle, palette.success),
            FeedbackKind.warning => (AppIcons.warning, palette.warn),
            FeedbackKind.error => (AppIcons.block, palette.danger),
          };
          return ExcludeSemantics(child: Icon(icon, size: 20, color: color));
        }),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ]),
    );

/// Shows [text] as a toast of [kind] (see [feedbackSnackBar]), replacing the one
/// on screen.
void showFeedback(BuildContext context, String text, {FeedbackKind kind = FeedbackKind.status}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(feedbackSnackBar(text, kind: kind));
}

/// The Phosphor icons used across the app, in one place (fonts bundled in
/// assets/fonts, MIT; codepoints from phosphor-icons/core).
abstract final class AppIcons {
  static const practice = IconData(0xe802, fontFamily: 'PhosphorRegular') /* waveform */;
  static const practiceOn = IconData(0xe802, fontFamily: 'PhosphorFill') /* waveform */;
  static const mirlo = IconData(0xe72c, fontFamily: 'PhosphorRegular') /* bird */;
  static const mirloOn = IconData(0xe72c, fontFamily: 'PhosphorFill') /* bird */;
  static const agenda = IconData(0xe7b4, fontFamily: 'PhosphorRegular') /* calendarDots */;
  static const agendaOn = IconData(0xe7b4, fontFamily: 'PhosphorFill') /* calendarDots */;
  static const profile = IconData(0xe4c4, fontFamily: 'PhosphorRegular') /* userCircle */;
  static const profileOn = IconData(0xe4c4, fontFamily: 'PhosphorFill') /* userCircle */;
  static const settings = IconData(0xe272, fontFamily: 'PhosphorRegular') /* gearSix */;
  static const settingsOn = IconData(0xe272, fontFamily: 'PhosphorFill') /* gearSix */;
  static const search = IconData(0xe68e, fontFamily: 'PhosphorFill') /* usersThree */;
  static const mic = IconData(0xe326, fontFamily: 'PhosphorFill') /* microphone */;
  static const micOff = IconData(0xe328, fontFamily: 'PhosphorFill') /* microphoneSlash */;
  static const micLine = IconData(0xe326, fontFamily: 'PhosphorRegular') /* microphone */;
  static const speaker = IconData(0xe44a, fontFamily: 'PhosphorRegular') /* speakerHigh */;
  static const pause = IconData(0xe39e, fontFamily: 'PhosphorFill') /* pause */;
  static const play = IconData(0xe3d0, fontFamily: 'PhosphorFill') /* play */;
  static const prev = IconData(0xe5a4, fontFamily: 'PhosphorFill') /* skipBack */;
  static const next = IconData(0xe5a6, fontFamily: 'PhosphorFill') /* skipForward */;
  static const fastForward = IconData(0xe6a6, fontFamily: 'PhosphorFill') /* fastForward */;
  static const timer = IconData(0xe492, fontFamily: 'PhosphorRegular') /* timer */;
  static const crown = IconData(0xe614, fontFamily: 'PhosphorFill') /* crown */;
  static const crownLine = IconData(0xe614, fontFamily: 'PhosphorRegular') /* crown */;
  static const record = IconData(0xe3ee, fontFamily: 'PhosphorRegular') /* record */;
  static const leave = IconData(0xe42a, fontFamily: 'PhosphorRegular') /* signOut */;
  static const eye = IconData(0xe220, fontFamily: 'PhosphorRegular') /* eye */;
  static const eyeOff = IconData(0xe224, fontFamily: 'PhosphorRegular') /* eyeSlash */;
  static const close = IconData(0xe4f6, fontFamily: 'PhosphorRegular') /* x */;
  static const check = IconData(0xe182, fontFamily: 'PhosphorBold') /* check */;
  static const checkCircle = IconData(0xe184, fontFamily: 'PhosphorFill') /* checkCircle */;
  static const plus = IconData(0xe3d4, fontFamily: 'PhosphorBold') /* plus */;
  static const apple = IconData(0xe516, fontFamily: 'PhosphorFill') /* appleLogo */;
  static const google = IconData(0xe292, fontFamily: 'PhosphorBold') /* googleLogo */;
  static const mail = IconData(0xe218, fontFamily: 'PhosphorRegular') /* envelopeSimple */;
  static const lock = IconData(0xe2fa, fontFamily: 'PhosphorFill') /* lock */;
  static const copy = IconData(0xe1ca, fontFamily: 'PhosphorRegular') /* copy */;
  static const idBadge = IconData(0xe6f6, fontFamily: 'PhosphorRegular') /* identificationBadge */;
  static const key = IconData(0xe2d6, fontFamily: 'PhosphorRegular') /* key */;
  static const password = IconData(0xe752, fontFamily: 'PhosphorRegular') /* password */;
  static const paintBrush = IconData(0xe6f0, fontFamily: 'PhosphorRegular') /* paintBrush */;
  static const database = IconData(0xe1de, fontFamily: 'PhosphorRegular') /* database */;
  static const broom = IconData(0xec54, fontFamily: 'PhosphorRegular') /* broom */;
  static const info = IconData(0xe2ce, fontFamily: 'PhosphorRegular') /* info */;
  static const bookOpen = IconData(0xe0e6, fontFamily: 'PhosphorRegular') /* bookOpen */;
  static const question = IconData(0xe3e8, fontFamily: 'PhosphorRegular') /* question */;
  static const lifebuoy = IconData(0xe63a, fontFamily: 'PhosphorRegular') /* lifebuoy */;
  static const chatText = IconData(0xe16e, fontFamily: 'PhosphorRegular') /* chatCircleText */;
  static const star = IconData(0xe46a, fontFamily: 'PhosphorRegular') /* star */;
  static const share = IconData(0xe408, fontFamily: 'PhosphorRegular') /* shareNetwork */;
  static const instagram = IconData(0xe2d0, fontFamily: 'PhosphorRegular') /* instagramLogo */;
  static const xLogo = IconData(0xe4bc, fontFamily: 'PhosphorRegular') /* xLogo */;
  static const whatsapp = IconData(0xe5d0, fontFamily: 'PhosphorRegular') /* whatsappLogo */;
  static const briefcase = IconData(0xe0ee, fontFamily: 'PhosphorRegular') /* briefcase */;
  static const newspaper = IconData(0xe344, fontFamily: 'PhosphorRegular') /* newspaper */;
  static const target = IconData(0xe47c, fontFamily: 'PhosphorRegular') /* target */;
  static const globe = IconData(0xe288, fontFamily: 'PhosphorRegular') /* globe */;
  static const caretDown = IconData(0xe136, fontFamily: 'PhosphorBold') /* caretDown */;
  static const caretRight = IconData(0xe13a, fontFamily: 'PhosphorRegular', matchTextDirection: true) /* caretRight */;
  static const back = IconData(0xe058, fontFamily: 'PhosphorRegular', matchTextDirection: true) /* arrowLeft */;
  static const chat = IconData(0xe178, fontFamily: 'PhosphorRegular') /* chatTeardropText */;
  static const chatOn = IconData(0xe178, fontFamily: 'PhosphorFill') /* chatTeardropText */;
  static const repeat = IconData(0xe038, fontFamily: 'PhosphorRegular') /* arrowCounterClockwise */;
  static const flag = IconData(0xea38, fontFamily: 'PhosphorRegular') /* flagCheckered */;
  static const shuffle = IconData(0xe422, fontFamily: 'PhosphorRegular') /* shuffle */;
  static const find = IconData(0xe30c, fontFamily: 'PhosphorRegular') /* magnifyingGlass */;
  static const swap = IconData(0xe83c, fontFamily: 'PhosphorRegular') /* swap */;
  static const books = IconData(0xe758, fontFamily: 'PhosphorRegular') /* books */;
  static const signal = IconData(0xe144, fontFamily: 'PhosphorRegular') /* cellSignalHigh */;
  static const send = IconData(0xe396, fontFamily: 'PhosphorFill', matchTextDirection: true) /* paperPlaneRight */;
  static const camera = IconData(0xe10e, fontFamily: 'PhosphorRegular') /* camera */;
  static const trash = IconData(0xe4a6, fontFamily: 'PhosphorRegular') /* trash */;
  static const image = IconData(0xe2ca, fontFamily: 'PhosphorRegular') /* image */;
  static const clock = IconData(0xe19a, fontFamily: 'PhosphorRegular') /* clock */;
  static const sparkle = IconData(0xe6a2, fontFamily: 'PhosphorFill') /* sparkle */;
  static const warning = IconData(0xe4e0, fontFamily: 'PhosphorRegular') /* warning */;
  static const skipPart = IconData(0xe6a6, fontFamily: 'PhosphorRegular') /* fastForward */;
  static const report = IconData(0xe244, fontFamily: 'PhosphorRegular') /* flag */;
  static const block = IconData(0xe3de, fontFamily: 'PhosphorRegular') /* prohibit */;
  static const menu = IconData(0xe208, fontFamily: 'PhosphorRegular') /* dotsThreeVertical */;
  static const more = IconData(0xe1fe, fontFamily: 'PhosphorBold') /* dotsThree */;
  static const bell = IconData(0xe0ce, fontFamily: 'PhosphorRegular') /* bell */;
  static const bellOff = IconData(0xe0d4, fontFamily: 'PhosphorRegular') /* bellSlash */;
  static const robot = IconData(0xe762, fontFamily: 'PhosphorFill') /* robot */;
  static const calendarPlus = IconData(0xe714, fontFamily: 'PhosphorFill') /* calendarPlus */;
  static const calendarCheck = IconData(0xe712, fontFamily: 'PhosphorFill') /* calendarCheck */;
  static const handshake = IconData(0xe582, fontFamily: 'PhosphorFill') /* handshake */;
  static const countdown = IconData(0xed2c, fontFamily: 'PhosphorFill') /* clockCountdown */;
  static const arrowRight = IconData(0xe06c, fontFamily: 'PhosphorBold', matchTextDirection: true) /* arrowRight */;
  static const wave = IconData(0xe580, fontFamily: 'PhosphorFill') /* handWaving */;
  static const users = IconData(0xe4d6, fontFamily: 'PhosphorFill') /* users */;
  static const lightning = IconData(0xe2de, fontFamily: 'PhosphorFill') /* lightning */;
  static const calendarStar = IconData(0xe8b2, fontFamily: 'PhosphorFill') /* calendarStar */;
}
