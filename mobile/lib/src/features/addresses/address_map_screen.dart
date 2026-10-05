import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/motion.dart';
import 'address_components.dart';
import 'address_copy.dart';

class AddressMapScreen extends StatefulWidget {
  const AddressMapScreen({this.initial, super.key});
  final LatLng? initial;
  @override
  State<AddressMapScreen> createState() => _AddressMapScreenState();
}

class _AddressMapScreenState extends State<AddressMapScreen> {
  late LatLng? selected = widget.initial;
  bool failed = false;
  @override
  Widget build(BuildContext context) {
    final copy = AddressCopy.of(context);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const AddressHeader(),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    copy.mapTitle,
                    style: V2.text(22, color: V2.ink, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(copy.mapHint, style: V2.text(14, color: V2.muted)),
                ],
              ),
            ),
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: FlutterMap(
                  options: MapOptions(
                    // Initial camera position is not a saved or confirmed pin.
                    initialCenter: selected ?? const LatLng(34.5553, 69.2075),
                    initialZoom: 15,
                    onTap: (_, point) => setState(() => selected = point),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.darmalton.pharmacy',
                      tileDisplay:
                          V2Motion.of(context, V2Motion.quick) == Duration.zero
                          ? const TileDisplay.instantaneous()
                          : const TileDisplay.fadeIn(
                              duration: Duration(milliseconds: 180),
                            ),
                      errorTileCallback: (_, _, _) {
                        if (!failed && mounted) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) setState(() => failed = true);
                          });
                        }
                      },
                    ),
                    if (selected != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: selected!,
                            width: 44,
                            height: 44,
                            child: const Icon(
                              Icons.location_pin,
                              size: 42,
                              color: V2.action,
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
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (failed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        copy.mapUnavailable,
                        style: V2.text(13, color: V2.muted),
                      ),
                    ),
                  if (selected != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        '${selected!.latitude.toStringAsFixed(6)}, ${selected!.longitude.toStringAsFixed(6)}',
                        textDirection: TextDirection.ltr,
                        style: V2.text(13),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  FilledButton(
                    key: const Key('address-confirm-location'),
                    onPressed: selected == null || failed
                        ? null
                        : () => Navigator.pop(context, selected),
                    style: FilledButton.styleFrom(
                      backgroundColor: V2.action,
                      minimumSize: const Size(0, 52),
                    ),
                    child: Text(copy.confirmLocation),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
