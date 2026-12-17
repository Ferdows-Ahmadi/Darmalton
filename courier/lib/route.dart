import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'controller.dart';
import 'delivery.dart';
import 'kit.dart';
import 'models.dart';

List<Widget> mapWidgets(BuildContext context, Dispatch c) {
  final ui = CourierStyle.of(context);
  final l = c.lang, job = c.target;
  if (job == null) return [ui.empty(l.noJobs, Icons.map_outlined)];
  final d = job.destination!;
  return [
    Wrap(
      spacing: 8,
      children: [
        for (final row in c.board!.jobs.where((j) => j.active))
          ChoiceChip(
            label: Text(row.number),
            selected: row.id == job.id,
            onSelected: (_) => c.tab(1, address: row.id),
          ),
      ],
    ),
    gap,
    address(context, c, job, map: true),
    gap,
    if (d.located)
      DestinationMap(c, d, key: ValueKey((job.id, d.lat, d.lon)))
    else
      ui.panel([ui.note(Icons.location_off_outlined, l.noMap)]),
    space,
    FilledButton(
      onPressed: () => c.open(job),
      child: Text(l.t('Delivery details', 'جزئیات تحویلی', 'د سپارنې معلومات')),
    ),
  ];
}

/// Destination tiles are optional. No background fetching or device position.
class DestinationMap extends StatefulWidget {
  const DestinationMap(this.c, this.d, {super.key});
  final Dispatch c;
  final Destination d;
  @override
  State<DestinationMap> createState() => _DestinationMapState();
}

class _DestinationMapState extends State<DestinationMap> {
  bool load = false, failed = false;
  @override
  Widget build(BuildContext context) {
    final ui = CourierStyle.of(context);
    final d = widget.d, l = widget.c.lang, point = LatLng(d.lat!, d.lon!);
    if (!load || failed) {
      return ui.panel([
        ui.note(
          Icons.map_outlined,
          failed
              ? l.noMap
              : l.t(
                  'Optional map. Loading shares the destination area with OpenStreetMap.',
                  'با باز کردن نقشه، ساحه مقصد با OpenStreetMap شریک می‌شود.',
                  'د نقشې په پرانیستلو د منزل سیمه د OpenStreetMap سره شریکېږي.',
                ),
        ),
        gap,
        OutlinedButton(
          onPressed: () => setState(() {
            load = true;
            failed = false;
          }),
          child: Text(
            failed ? l.retry : l.t('Load map', 'نمایش نقشه', 'نقشه ښکاره کړئ'),
          ),
        ),
      ]);
    }
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        height: 265,
        child: Stack(
          children: [
            FlutterMap(
              options: MapOptions(
                initialCenter: point,
                initialZoom: 14,
                maxZoom: 16,
                minZoom: 9,
                interactionOptions: const InteractionOptions(
                  flags:
                      InteractiveFlag.pinchZoom |
                      InteractiveFlag.drag |
                      InteractiveFlag.doubleTapZoom,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  panBuffer: 0,
                  userAgentPackageName: 'com.darmalton.courier',
                  errorTileCallback: (_, _, _) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && !failed) setState(() => failed = true);
                    });
                  },
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: point,
                      width: 46,
                      height: 46,
                      alignment: Alignment.topCenter,
                      child: const Icon(
                        Icons.location_on_rounded,
                        color: Color(0xff136845),
                        size: 46,
                        shadows: [Shadow(color: Colors.white, blurRadius: 4)],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            PositionedDirectional(
              end: 0,
              bottom: 0,
              child: Material(
                color: ui.surface,
                child: TextButton(
                  onPressed: () => external(
                    widget.c,
                    Uri.parse('https://www.openstreetmap.org/copyright'),
                  ),
                  child: const Text(
                    '© OpenStreetMap contributors',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
