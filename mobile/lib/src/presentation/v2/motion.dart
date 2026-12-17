import 'package:flutter/material.dart';
import 'tokens.dart';

abstract final class V2Motion {
  static const quick = Duration(milliseconds: 160);
  static const surface = Duration(milliseconds: 240);
  static const slide = Duration(milliseconds: 230);

  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

/// Lightweight loading shimmer; disabled with the platform reduce-motion setting.
class V2Shimmer extends StatefulWidget {
  const V2Shimmer({this.height, super.key});
  final double? height;
  @override
  State<V2Shimmer> createState() => _V2ShimmerState();
}

class _V2ShimmerState extends State<V2Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.stop();
    } else if (!controller.isAnimating) {
      controller.repeat();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (_, _) => Container(
      height: widget.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        gradient: LinearGradient(
          begin: Alignment(-2 + 3 * controller.value, 0),
          end: Alignment(-1 + 3 * controller.value, 0),
          colors: [
            V2.of(context).surface,
            Color(0xFFE1EAFA),
            V2.of(context).surface,
          ],
        ),
      ),
    ),
  );
}
