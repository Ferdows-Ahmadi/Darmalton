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
    this.homeDiscovery = false,
  });
  final String artwork, title, subtitle, cta;
  final bool network;
  final bool homeDiscovery;
  final double ratio;
}

class V2Campaign extends StatelessWidget {
  const V2Campaign({
    required this.data,
    required this.onTap,
    this.homePrescription = false,
    super.key,
  });
  final V2CampaignData data;
  final VoidCallback? onTap;
  final bool homePrescription;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final small = c.maxWidth < 220;
      if (homePrescription) {
        return _HomePrescriptionCampaign(data: data, onTap: onTap);
      }
      return Material(
        color: V2.of(context).surface,
        borderRadius: V2.campaignRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxWidth / data.ratio),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: data.network
                        ? CachedNetworkImage(
                            imageUrl: data.artwork,
                            fit: BoxFit.cover,
                            alignment: Alignment.center,
                            fadeInDuration: Duration.zero,
                            errorWidget: (_, _, _) =>
                                ColoredBox(color: V2.of(context).surface),
                          )
                        : Image.asset(
                            data.artwork,
                            fit: BoxFit.cover,
                            alignment: Alignment.center,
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
                          const Color(0xFFf5f6f6).withValues(alpha: .78),
                          const Color(0xFFf5f6f6).withValues(alpha: .10),
                          V2.of(context).panel.withValues(alpha: 0),
                        ],
                        stops: const [0, .38, .68],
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
                            : c.maxWidth < 400
                            ? .70
                            : .58),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            data.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: V2.text(
                              small
                                  ? 16
                                  : c.maxWidth < 400
                                  ? 20
                                  : 22,
                              weight: FontWeight.w700,
                              color: V2.of(context).ink,
                              height: 1.3,
                            ),
                          ),
                          if (!small && data.subtitle.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              data.subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: V2.text(
                                12,
                                color: V2.of(context).action,
                                height: 1.45,
                              ),
                            ),
                          ],
                          if (onTap != null) ...[
                            SizedBox(height: small ? 4 : 10),
                            if (small)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    data.cta,
                                    style: V2.text(
                                      12,
                                      weight: FontWeight.w700,
                                      color: V2.of(context).action,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.arrow_forward,
                                    size: 16,
                                    color: V2.of(context).action,
                                  ),
                                ],
                              )
                            else
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 44,
                                ),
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
                                                    ? V2.of(context).action
                                                    : Colors.white,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Icon(
                                            Icons.arrow_forward,
                                            size: 16,
                                            color: small
                                                ? V2.of(context).action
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

/// This source has the phone on its right and a readable Rx mark. For RTL,
/// reposition unmirrored crops; never reverse the lettering in the photograph.
class _HomePrescriptionCampaign extends StatelessWidget {
  const _HomePrescriptionCampaign({required this.data, required this.onTap});
  final V2CampaignData data;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final english = Directionality.of(context) == TextDirection.ltr;
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final height =
          (box.maxWidth < 330 ? 148.0 : 130.0) + (scale - 1).clamp(0, 1) * 170;
      return Material(
        color: V2.of(context).surface,
        borderRadius: V2.campaignRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: english
                        ? Image.asset(data.artwork, fit: BoxFit.cover)
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              // Extend the source's clean left-side crop across
                              // the background, retaining its photographic tones.
                              ClipRect(
                                child: OverflowBox(
                                  alignment: Alignment.centerLeft,
                                  minWidth: box.maxWidth * 2.6,
                                  maxWidth: box.maxWidth * 2.6,
                                  child: Image.asset(
                                    data.artwork,
                                    width: box.maxWidth * 2.6,
                                    height: height,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: SizedBox(
                                  width: box.maxWidth * .54,
                                  height: height,
                                  child: ShaderMask(
                                    blendMode: BlendMode.dstIn,
                                    shaderCallback: (rect) => LinearGradient(
                                      colors: [
                                        V2.of(context).panel,
                                        V2.of(context).panel,
                                        Colors.transparent,
                                      ],
                                      stops: [0, .8, 1],
                                    ).createShader(rect),
                                    child: Image.asset(
                                      data.artwork,
                                      fit: BoxFit.cover,
                                      alignment: Alignment.centerRight,
                                    ),
                                  ),
                                ),
                              ),
                            ],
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
                          V2.of(context).panel.withValues(alpha: .35),
                          V2.of(context).panel.withValues(alpha: 0),
                        ],
                        stops: const [0, .64],
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 13),
                    child: SizedBox(
                      width: box.maxWidth * .42,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            data.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: english
                                ? TextAlign.left
                                : TextAlign.right,
                            style: V2.text(
                              16,
                              weight: FontWeight.w700,
                              color: V2.of(context).ink,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            data.subtitle,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            textAlign: english
                                ? TextAlign.left
                                : TextAlign.right,
                            style: V2.text(
                              10,
                              color: V2.of(context).action,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (onTap != null)
                            Align(
                              alignment: english
                                  ? Alignment.centerLeft
                                  : Alignment.centerRight,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 36,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: V2.action,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: Text(
                                    data.cta,
                                    style: V2.text(
                                      10,
                                      weight: FontWeight.w700,
                                      color: Colors.white,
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
            ),
          ),
        ),
      );
    },
  );
}
