import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/motion.dart';
import 'address_components.dart';
import 'address_copy.dart';

const _tileUrl = String.fromEnvironment(
  'DARMALTON_TILE_URL',
  defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
);
const _attribution = String.fromEnvironment(
  'DARMALTON_TILE_ATTRIBUTION',
  defaultValue: '© OpenStreetMap contributors',
);

bool validMapSource(String template, String attribution) {
  final uri = Uri.tryParse(template);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      attribution.trim().isNotEmpty &&
      ['{z}', '{x}', '{y}'].every(template.contains) &&
      (uri.host != 'tile.openstreetmap.org' ||
          attribution.contains('OpenStreetMap'));
}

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
    final configured = validMapSource(_tileUrl, _attribution);
    return Scaffold(
      backgroundColor: V2.of(context).panel,
      appBar: AddressHeader(title: copy.mapTitle),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    copy.mapHint,
                    style: V2.text(14, color: V2.of(context).muted),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: !configured
                    ? Center(child: Text(copy.mapUnavailable))
                    : FlutterMap(
                        options: MapOptions(
                          // Initial camera position is not a saved or confirmed pin.
                          initialCenter:
                              selected ?? const LatLng(34.5553, 69.2075),
                          initialZoom: 15,
                          onTap: (_, point) => setState(() => selected = point),
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: _tileUrl,
                            userAgentPackageName: 'com.darmalton.pharmacy',
                            tileDisplay:
                                V2Motion.of(context, V2Motion.quick) ==
                                    Duration.zero
                                ? const TileDisplay.instantaneous()
                                : const TileDisplay.fadeIn(
                                    duration: Duration(milliseconds: 180),
                                  ),
                            errorTileCallback: (_, _, _) {
                              if (!failed && mounted) {
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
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
                                  child: Icon(
                                    Icons.location_pin,
                                    size: 42,
                                    color: V2.of(context).action,
                                  ),
                                ),
                              ],
                            ),
                          const Align(
                            alignment: Alignment.bottomRight,
                            child: ColoredBox(
                              color: Color(0xF5FFFFFF),
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                child: Text(
                                  _attribution,
                                  style: TextStyle(
                                    color: Color(0xFF182934),
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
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
                        style: V2.text(13, color: V2.of(context).muted),
                      ),
                    ),
                  if (selected != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        '${selected!.latitude.toStringAsFixed(6)}, ${selected!.longitude.toStringAsFixed(6)}',
                        textDirection: TextDirection.ltr,
                        style: V2.of(context).text(13),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  FilledButton(
                    key: const Key('address-confirm-location'),
                    onPressed: selected == null || failed || !configured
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
