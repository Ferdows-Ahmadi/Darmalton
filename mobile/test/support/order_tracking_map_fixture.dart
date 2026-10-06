// Future live-card visual review ONLY. No lib/ file imports this fixture.
// The map uses the existing OSM provider; positions are fixed test coordinates.
// No route line, courier identity, calling, messaging, or simulated movement.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/tokens.dart';
import 'package:darmalton_pharmacy/src/features/cart/cart_components.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_confirmation_components.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_components.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_copy.dart';
import 'package:go_router/go_router.dart';

class TrackingMapPreviewScreen extends StatelessWidget {
  const TrackingMapPreviewScreen({required this.order, super.key});
  final Order order;
  @override
  Widget build(BuildContext context) {
    final copy = TrackingCopy.of(context);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: TrackingHeader(
        back: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/orders');
          }
        },
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
          children: [
            Text(
              copy.title,
              style: V2.text(
                22,
                color: V2.ink,
                weight: FontWeight.w700,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              copy.subtitle,
              style: V2.text(13, color: V2.muted, height: 1.4),
            ),
            const SizedBox(height: 12),
            TrackingNumber(number: order.orderNumber),
            const SizedBox(height: 8),
            TrackingStatusBanner(status: order.status),
            const SizedBox(height: 10),
            TrackingTimeline(order: order),
            const SizedBox(height: 8),
            const CourierMapUIFixture(),
            const SizedBox(height: 8),
            TrackingItems(order: order),
            const SizedBox(height: 8),
            const TrackingFooter(),
          ],
        ),
      ),
    );
  }
}

class CourierMapUIFixture extends StatefulWidget {
  const CourierMapUIFixture({super.key});
  @override
  State<CourierMapUIFixture> createState() => _CourierMapUIFixtureState();
}

class _CourierMapUIFixtureState extends State<CourierMapUIFixture> {
  bool failed = false;
  static const courier = LatLng(34.5318, 69.1595),
      destination = LatLng(34.5358, 69.1675);
  @override
  Widget build(BuildContext context) {
    final copy = TrackingCopy.of(context);
    return ConfirmationPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            copy.t(
              'نمونهٔ نمایشی — موقعیت واقعی پیک نیست',
              'UI FIXTURE — NOT COURIER DATA',
            ),
            style: V2.text(
              11,
              color: CartColors.prescription,
              weight: FontWeight.w700,
            ),
          ),
          Text(
            copy.t(
              'موقعیت زنده (نمونهٔ آزمایشی)',
              'Live location (test preview)',
            ),
            style: V2.text(14, color: V2.ink, weight: FontWeight.w700),
          ),
          Text(
            copy.t(
              'نقاط ثابت آزمایشی؛ به‌روزرسانی زنده وجود ندارد.',
              'Fixed test points. No live updates.',
            ),
            style: V2.text(11, color: V2.muted),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 180,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: FlutterMap(
                  options: const MapOptions(
                    initialCenter: LatLng(34.534, 69.164),
                    initialZoom: 14.5,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.darmalton.pharmacy',
                      tileDisplay: const TileDisplay.instantaneous(),
                      errorTileCallback: (_, _, _) {
                        if (!failed && mounted) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) setState(() => failed = true);
                          });
                        }
                      },
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: courier,
                          width: 34,
                          height: 34,
                          child: Container(
                            decoration: BoxDecoration(
                              color: V2.action,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.local_shipping_outlined,
                              color: Colors.white,
                              size: 23,
                            ),
                          ),
                        ),
                        Marker(
                          point: destination,
                          width: 38,
                          height: 38,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(color: V2.brand, width: 2),
                            ),
                            child: const Icon(
                              Icons.home_outlined,
                              color: V2.action,
                              size: 26,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const RichAttributionWidget(
                      attributions: [
                        TextSourceAttribution('OpenStreetMap contributors'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (failed)
            Text(
              copy.t('نقشه در دسترس نیست.', 'Map unavailable.'),
              style: V2.text(11, color: V2.muted),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              const CircleAvatar(
                radius: 16,
                backgroundColor: V2.surface,
                child: Icon(
                  Icons.local_shipping_outlined,
                  size: 20,
                  color: V2.action,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  copy.t(
                    'پیک آزمایشی · بدون معلومات شخصی',
                    'Test courier · no personal information',
                  ),
                  style: V2.text(11, color: V2.body),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
