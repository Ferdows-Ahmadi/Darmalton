import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'tokens.dart';

/// Artwork is the complete background. UI copy/CTA remain live and accessible.
class V2CampaignData {
  const V2CampaignData({
    required this.artwork,
    required this.title,
    required this.cta,
    this.subtitle = '',
    this.network = false,
    this.ratio = 2.2,
  });
  final String artwork, title, subtitle, cta;
  final bool network;
  final double ratio;
}

class V2Campaign extends StatelessWidget {
  const V2Campaign({required this.data, required this.onTap, super.key});
  final V2CampaignData data;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final narrow = c.maxWidth < 300;
      final small = c.maxWidth < 220;
      final rtl = Directionality.of(context) == TextDirection.rtl;
      return Material(
        color: V2.surface,
        borderRadius: V2.campaignRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxWidth / data.ratio),
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: rtl ? -c.maxWidth * .48 : 0,
                  right: rtl ? c.maxWidth * .48 : 0,
                  child: ExcludeSemantics(
                    child: data.network
                        ? CachedNetworkImage(
                            imageUrl: data.artwork,
                            fit: BoxFit.cover,
                            alignment: Alignment.centerRight,
                            fadeInDuration: Duration.zero,
                            errorWidget: (_, _, _) =>
                                const ColoredBox(color: V2.surface),
                          )
                        : Image.asset(
                            data.artwork,
                            fit: BoxFit.cover,
                            alignment: Alignment.centerRight,
                          ),
                  ),
                ),
                // Readability veil only; photography, color and atmosphere live in the artwork.
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.centerStart,
                        end: AlignmentDirectional.centerEnd,
                        colors: [
                          const Color(0xFFF3F3EB).withValues(alpha: .78),
                          const Color(0xFFF3F3EB).withValues(alpha: .20),
                          Colors.white.withValues(alpha: 0),
                        ],
                        stops: const [0, .38, .65],
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SizedBox(
                    width:
                        c.maxWidth *
                        (c.maxWidth < 220
                            ? .92
                            : scale > 1.2
                            ? .72
                            : narrow
                            ? .62
                            : .58),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            data.title,
                            style: V2.text(
                              small
                                  ? 16
                                  : narrow
                                  ? 20
                                  : 22,
                              weight: FontWeight.w700,
                              color: V2.ink,
                              height: 1.3,
                            ),
                          ),
                          if (!small && data.subtitle.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              data.subtitle,
                              style: V2.text(
                                12,
                                color: V2.action,
                                height: 1.45,
                              ),
                            ),
                          ],
                          if (onTap != null) ...[
                            const SizedBox(height: 10),
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 44),
                              child: Center(
                                widthFactor: 1,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: small
                                        ? Colors.transparent
                                        : V2.action,
                                    borderRadius: V2.cardRadius,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            data.cta,
                                            style: V2.text(
                                              12,
                                              weight: FontWeight.w700,
                                              color: small
                                                  ? V2.action
                                                  : Colors.white,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Icon(
                                          Icons.arrow_forward,
                                          size: 16,
                                          color: small
                                              ? V2.action
                                              : Colors.white,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
