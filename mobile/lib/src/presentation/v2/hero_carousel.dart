import 'dart:async';
import 'package:flutter/material.dart';
import 'campaign.dart';
import 'tokens.dart';

class V2HeroCarousel extends StatefulWidget {
  const V2HeroCarousel({required this.campaigns, super.key});
  final List<(V2CampaignData, VoidCallback?)> campaigns;
  @override
  State<V2HeroCarousel> createState() => _V2HeroCarouselState();
}

class _V2HeroCarouselState extends State<V2HeroCarousel>
    with WidgetsBindingObserver {
  Timer? timer;
  int index = 0;
  bool dragging = false, resumed = true;
  double drag = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reset();
  }

  @override
  void didUpdateWidget(covariant V2HeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (index >= widget.campaigns.length) index = 0;
    _reset();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    resumed = state == AppLifecycleState.resumed;
    _reset();
  }

  void _reset() {
    timer?.cancel();
    if (!mounted ||
        dragging ||
        !resumed ||
        widget.campaigns.length < 2 ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    timer = Timer(const Duration(seconds: 6), () {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent != false &&
          TickerMode.valuesOf(context).enabled) {
        setState(() => index = (index + 1) % widget.campaigns.length);
      }
      _reset();
    });
  }

  void _select(int next) {
    setState(() => index = next % widget.campaigns.length);
    _reset();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final campaign = widget.campaigns[index];
    return Column(
      children: [
        GestureDetector(
          onHorizontalDragStart: (_) {
            dragging = true;
            drag = 0;
            timer?.cancel();
          },
          onHorizontalDragUpdate: (d) => drag += d.delta.dx,
          onHorizontalDragCancel: () {
            dragging = false;
            _reset();
          },
          onHorizontalDragEnd: (_) {
            dragging = false;
            if (drag.abs() > 30) {
              final forward = Directionality.of(context) == TextDirection.rtl
                  ? drag > 0
                  : drag < 0;
              _select(index + (forward ? 1 : -1));
            } else {
              _reset();
            }
          },
          child: AnimatedSize(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            child: V2Campaign(
              key: ValueKey(index),
              data: campaign.$1,
              onTap: campaign.$2 == null
                  ? null
                  : () {
                      _reset();
                      campaign.$2!();
                    },
            ),
          ),
        ),
        if (widget.campaigns.length > 1)
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < widget.campaigns.length; i++)
                IconButton(
                  tooltip: '${i + 1} / ${widget.campaigns.length}',
                  onPressed: () => _select(i),
                  icon: Icon(
                    Icons.circle,
                    size: i == index ? 9 : 6,
                    color: i == index ? V2.action : V2.line,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
