import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/strings.dart';
import 'campaign.dart';
import 'motion.dart';
import 'tokens.dart';

final homeCarouselRouteObserver = RouteObserver<PageRoute<dynamic>>();

class V2HeroCarousel extends StatefulWidget {
  const V2HeroCarousel({
    required this.campaigns,
    this.visible = true,
    this.initialIndex = 0,
    this.onIndexChanged,
    super.key,
  });

  final List<(V2CampaignData, VoidCallback?)> campaigns;
  final bool visible;
  final int initialIndex;
  final ValueChanged<int>? onIndexChanged;

  @override
  State<V2HeroCarousel> createState() => _V2HeroCarouselState();
}

class _V2HeroCarouselState extends State<V2HeroCarousel>
    with WidgetsBindingObserver, RouteAware {
  late final PageController pages;
  Timer? timer;
  PageRoute<dynamic>? route;
  late int absolutePage;
  bool appActive = true;
  bool routeActive = true;
  bool touching = false;
  bool animating = false;
  bool userPaused = false;
  bool focusPaused = false;

  int get index => absolutePage % widget.campaigns.length;

  @override
  void initState() {
    super.initState();
    absolutePage = 3000 + widget.initialIndex;
    pages = PageController(initialPage: absolutePage);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _schedule();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextRoute = ModalRoute.of(context);
    if (nextRoute is PageRoute<dynamic> && nextRoute != route) {
      if (route != null) homeCarouselRouteObserver.unsubscribe(this);
      route = nextRoute;
      homeCarouselRouteObserver.subscribe(this, nextRoute);
    }
    _precacheNext();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _schedule();
    });
  }

  @override
  void didUpdateWidget(covariant V2HeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) _schedule();
  }

  @override
  void didPushNext() {
    routeActive = false;
    timer?.cancel();
  }

  @override
  void didPopNext() {
    routeActive = true;
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    appActive = state == AppLifecycleState.resumed;
    _schedule();
  }

  @override
  void didChangeAccessibilityFeatures() => _schedule();

  bool get canRotate =>
      mounted &&
      widget.visible &&
      widget.campaigns.length > 1 &&
      appActive &&
      routeActive &&
      !touching &&
      !animating &&
      !userPaused &&
      !focusPaused &&
      !MediaQuery.disableAnimationsOf(context) &&
      TickerMode.valuesOf(context).enabled;

  void _schedule() {
    timer?.cancel();
    if (!canRotate) return;
    timer = Timer(const Duration(seconds: 6), () => _moveTo(absolutePage + 1));
  }

  Future<void> _moveTo(int target) async {
    if (!mounted || !pages.hasClients || animating) return;
    timer?.cancel();
    animating = true;
    try {
      await pages.animateToPage(
        target,
        duration: V2Motion.of(context, const Duration(milliseconds: 450)),
        curve: Curves.easeOutCubic,
      );
    } finally {
      animating = false;
      if (mounted) _schedule();
    }
  }

  void _select(int selected) {
    if (selected == index) {
      _schedule();
      return;
    }
    var delta = selected - index;
    if (delta > widget.campaigns.length / 2) delta -= widget.campaigns.length;
    if (delta < -widget.campaigns.length / 2) delta += widget.campaigns.length;
    _moveTo(absolutePage + delta);
  }

  void _toggleUserPause() {
    setState(() => userPaused = !userPaused);
    _schedule();
  }

  void _precacheNext() {
    if (!mounted || widget.campaigns.isEmpty) return;
    final data = widget.campaigns[(index + 1) % widget.campaigns.length].$1;
    if (!data.network) {
      precacheImage(
        ResizeImage(AssetImage(data.artwork), width: 1200),
        context,
        onError: (_, _) {},
      );
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    homeCarouselRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final height = widget.campaigns.any((c) => c.$1.homeDiscovery)
          ? _discoveryHeight(context, box.maxWidth, widget.campaigns)
          : math.max(146.0, box.maxWidth / 2.5) +
                math.max(0.0, scale - 1) * 100;
      return SizedBox(
        height: height,
        child: Material(
          color: V2.of(context).surface,
          borderRadius: V2.campaignRadius,
          clipBehavior: Clip.antiAlias,
          child: Semantics(
            onDidGainAccessibilityFocus: () {
              focusPaused = true;
              timer?.cancel();
            },
            onDidLoseAccessibilityFocus: () {
              focusPaused = false;
              _schedule();
            },
            child: Focus(
              onFocusChange: (focused) {
                focusPaused = focused;
                _schedule();
              },
              child: Stack(
                children: [
                  Listener(
                    onPointerDown: (_) {
                      touching = true;
                      timer?.cancel();
                    },
                    onPointerUp: (_) {
                      touching = false;
                      _schedule();
                    },
                    onPointerCancel: (_) {
                      touching = false;
                      _schedule();
                    },
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (notification is ScrollStartNotification) {
                          timer?.cancel();
                        }
                        if (notification is ScrollEndNotification) _schedule();
                        return false;
                      },
                      child: PageView.builder(
                        key: const Key('home-hero-pages'),
                        controller: pages,
                        onPageChanged: (page) {
                          absolutePage = page;
                          widget.onIndexChanged?.call(index);
                          _precacheNext();
                          setState(() {});
                          if (!animating && !touching) _schedule();
                        },
                        itemBuilder: (_, page) {
                          final slide = page % widget.campaigns.length;
                          final campaign = widget.campaigns[slide];
                          return _HomeHeroSlide(
                            data: campaign.$1,
                            onTap: campaign.$2,
                            copyRight: slide == 0,
                            position: slide + 1,
                            count: widget.campaigns.length,
                          );
                        },
                      ),
                    ),
                  ),
                  if (widget.campaigns.length > 1)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Semantics(
                          onLongPress: _toggleUserPause,
                          hint: userPaused
                              ? DariStrings.t(
                                  'برای ادامه نمایش خودکار اسلایدها نگه دارید',
                                  'Long press indicators to resume automatic slides',
                                )
                              : DariStrings.t(
                                  'برای توقف نمایش خودکار اسلایدها نگه دارید',
                                  'Long press indicators to pause automatic slides',
                                ),
                          child: GestureDetector(
                            key: const Key('home-hero-indicators'),
                            excludeFromSemantics: true,
                            onLongPress: _toggleUserPause,
                            child: AnimatedBuilder(
                              animation: pages,
                              builder: (_, _) {
                                final progress =
                                    pages.hasClients &&
                                        pages.position.haveDimensions
                                    ? pages.page ?? absolutePage.toDouble()
                                    : absolutePage.toDouble();
                                return Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: SizedBox(
                                    width: 96,
                                    height: 36,
                                    child: Stack(
                                      alignment: Alignment.bottomCenter,
                                      children: [
                                        const Positioned(
                                          bottom: 0,
                                          child: CustomPaint(
                                            size: Size(96, 14),
                                            painter: _HeroIndicatorNotch(),
                                          ),
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            for (
                                              var i = 0;
                                              i < widget.campaigns.length;
                                              i++
                                            )
                                              Semantics(
                                                button: true,
                                                selected: index == i,
                                                label:
                                                    '${i + 1} / ${widget.campaigns.length}',
                                                child: InkWell(
                                                  onTap: () => _select(i),
                                                  child: SizedBox(
                                                    width: 28,
                                                    height: 36,
                                                    child: Align(
                                                      alignment:
                                                          const Alignment(
                                                            0,
                                                            .65,
                                                          ),
                                                      child: Container(
                                                        width:
                                                            6 +
                                                            14 *
                                                                (1 -
                                                                        ((progress %
                                                                                    widget.campaigns.length) -
                                                                                i)
                                                                            .abs())
                                                                    .clamp(
                                                                      0.0,
                                                                      1.0,
                                                                    ),
                                                        height: 5,
                                                        decoration: BoxDecoration(
                                                          color: index == i
                                                              ? V2.action
                                                              : V2
                                                                    .of(context)
                                                                    .line,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                6,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _HeroIndicatorNotch extends CustomPainter {
  const _HeroIndicatorNotch();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, h)
      ..cubicTo(8, h, 12, h - 2, 17, h - 7)
      ..cubicTo(22, 2, 27, 0, 36, 0)
      ..lineTo(w - 36, 0)
      ..cubicTo(w - 27, 0, w - 22, 2, w - 17, h - 7)
      ..cubicTo(w - 12, h - 2, w - 8, h, w, h)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _HeroIndicatorNotch oldDelegate) => false;
}

class _HomeHeroSlide extends StatelessWidget {
  const _HomeHeroSlide({
    required this.data,
    required this.onTap,
    required this.copyRight,
    required this.position,
    required this.count,
  });

  final V2CampaignData data;
  final VoidCallback? onTap;
  final bool copyRight;
  final int position, count;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (data.homeDiscovery) {
        return _DiscoveryHeroContent(data: data, onTap: onTap);
      }

      final compact = box.maxWidth < 325;
      return Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: data.network
                  ? Image.network(
                      data.artwork,
                      fit: BoxFit.cover,
                      alignment: copyRight
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) =>
                          ColoredBox(color: V2.of(context).surface),
                    )
                  : Image(
                      image: ResizeImage(AssetImage(data.artwork), width: 1200),
                      fit: BoxFit.cover,
                      alignment: copyRight
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) =>
                          ColoredBox(color: V2.of(context).surface),
                    ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: copyRight
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  end: copyRight ? Alignment.centerLeft : Alignment.centerRight,
                  colors: [
                    V2.of(context).panel.withValues(alpha: .29),
                    Colors.transparent,
                  ],
                  stops: const [0, .7],
                ),
              ),
            ),
          ),
          Align(
            alignment: copyRight ? Alignment.centerRight : Alignment.centerLeft,
            child: SizedBox(
              width:
                  box.maxWidth *
                  (copyRight
                      ? .43
                      : compact
                      ? .54
                      : .49),
              child: Padding(
                padding: EdgeInsets.only(
                  left: copyRight ? 0 : 10,
                  right: copyRight ? 10 : 0,
                  bottom: 8,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment:
                      Directionality.of(context) == TextDirection.rtl
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.title,
                      maxLines: copyRight ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: Directionality.of(context) == TextDirection.rtl
                          ? TextAlign.right
                          : TextAlign.left,
                      style: V2.text(
                        compact ? 16 : 19,
                        weight: FontWeight.w700,
                        color: V2.of(context).ink,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      data.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: Directionality.of(context) == TextDirection.rtl
                          ? TextAlign.right
                          : TextAlign.left,
                      style: V2.text(
                        compact ? 9 : 10,
                        color: V2.of(context).action,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      button: true,
                      label: '${data.cta}, $position / $count',
                      child: Material(
                        color: V2.action,
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          onTap: onTap,
                          borderRadius: BorderRadius.circular(18),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            child: Text(
                              data.cta,
                              style: V2.text(
                                10,
                                weight: FontWeight.w700,
                                color: Colors.white,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

// Measure the bounded live copy rather than shrinking text or relying on a
// device-specific height. All slides share the largest required stage.
double _discoveryHeight(
  BuildContext context,
  double width,
  List<(V2CampaignData, VoidCallback?)> campaigns,
) {
  final copyWidth = width * .53 - 16;
  double measure(String text, TextStyle style, double available, int? lines) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: lines,
      ellipsis: lines == null ? null : '…',
    )..layout(maxWidth: available);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  var height = math.max(140.0, width / 2.8);
  for (final (data, action) in campaigns.where((c) => c.$1.homeDiscovery)) {
    final title = measure(
      data.title,
      V2.text(
        18.5,
        weight: FontWeight.w700,
        color: V2.of(context).ink,
        height: 1.1,
      ),
      copyWidth,
      3,
    );
    final subtitle = measure(
      data.subtitle,
      V2.text(11.5, color: V2.of(context).action, height: 1.2),
      copyWidth,
      2,
    );
    final cta = action == null
        ? 0.0
        : math.max(
            44.0,
            measure(
                  data.cta,
                  V2
                      .of(context)
                      .text(11.5, weight: FontWeight.w700, height: 1.2),
                  copyWidth - 46,
                  null,
                ) +
                8,
          );
    height = math.max(height, title + subtitle + cta + 29);
  }
  return height;
}

/// Directional photographic composition; carousel lifecycle/timing stays owned
/// by V2HeroCarousel. Only these text-free backgrounds may be mirrored.
class _DiscoveryHeroContent extends StatelessWidget {
  const _DiscoveryHeroContent({required this.data, required this.onTap});
  final V2CampaignData data;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final rtl = Directionality.of(context) == TextDirection.rtl;
      return Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: Transform.flip(
                flipX: rtl,
                child: Image.asset(
                  data.artwork,
                  fit: BoxFit.cover,
                  cacheWidth: 1200,
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.centerStart,
                  end: AlignmentDirectional.centerEnd,
                  colors: [
                    V2
                        .of(context)
                        .adapt(
                          const Color(0xffe4fbf3),
                          V2.of(context).successSurface,
                        )
                        .withValues(alpha: .36),
                    Colors.transparent,
                  ],
                  stops: const [0, .68],
                ),
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox(
              width: box.maxWidth * .53,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(13, 8, 3, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: V2.text(
                        18.5,
                        weight: FontWeight.w700,
                        color: V2.of(context).ink,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      data.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: V2.text(
                        11.5,
                        color: V2.of(context).action,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (onTap != null)
                      Material(
                        color: V2.action,
                        borderRadius: BorderRadius.circular(24),
                        child: InkWell(
                          onTap: onTap,
                          borderRadius: BorderRadius.circular(24),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 44),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      data.cta,
                                      style: V2.text(
                                        11.5,
                                        weight: FontWeight.w700,
                                        color: Colors.white,
                                        height: 1.2,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Icon(
                                    Icons.arrow_forward,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
