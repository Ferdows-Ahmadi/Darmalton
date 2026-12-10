import 'dart:async';
import 'package:flutter/material.dart';
import '../core/strings.dart';
import '../presentation/v2/tokens.dart';

/// Mounted only while a real request is pending; no minimum display delay.
class CompletionLoading extends StatefulWidget {
  const CompletionLoading({this.detail = false, super.key});
  final bool detail;
  @override
  State<CompletionLoading> createState() => _CompletionLoadingState();
}

class _CompletionLoadingState extends State<CompletionLoading>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  Timer? timer;
  bool slow = false, active = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => slow = true);
    });
  }

  void sync() {
    if (active &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context)) {
      if (!controller.isAnimating) controller.repeat();
    } else {
      controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    sync();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  Widget bar(double height, {double? width}) => Container(
    height: height,
    width: width,
    decoration: BoxDecoration(
      color: V2.surface,
      borderRadius: BorderRadius.circular(8),
    ),
  );
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: DariStrings.t(
      slow ? 'هنوز در حال بارگذاری…' : 'در حال بارگذاری محصولات',
      slow ? 'Still loading…' : 'Loading products',
    ),
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            AnimatedBuilder(
              animation: controller,
              builder: (context, child) => ShaderMask(
                blendMode: BlendMode.srcATop,
                shaderCallback: (rect) => LinearGradient(
                  colors: const [V2.surface, V2.line, V2.surface],
                  begin: Alignment(-2 + controller.value * 4, 0),
                  end: Alignment(-1 + controller.value * 4, 0),
                ).createShader(rect),
                child: child,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.detail) ...[
                    bar(208),
                    const SizedBox(height: 16),
                    bar(22),
                    const SizedBox(height: 10),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: bar(14, width: 180),
                    ),
                    const SizedBox(height: 24),
                    bar(48),
                    const SizedBox(height: 12),
                    bar(115),
                  ] else
                    for (var row = 0; row < 2; row++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var column = 0; column < 3; column++)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  child: Column(
                                    children: [
                                      bar(86),
                                      const SizedBox(height: 8),
                                      bar(13),
                                      const SizedBox(height: 6),
                                      bar(10),
                                      const SizedBox(height: 10),
                                      bar(32),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
            if (slow)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  DariStrings.t('هنوز در حال بارگذاری…', 'Still loading…'),
                  style: V2.text(13, color: V2.muted),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
