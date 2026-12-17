import 'package:darmalton_pharmacy/src/features/addresses/address_map_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('map provider requires HTTPS, coordinates and visible attribution', () {
    const osm = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
    expect(validMapSource(osm, '© OpenStreetMap contributors'), isTrue);
    expect(validMapSource(osm, 'Other'), isFalse);
    expect(
      validMapSource(osm.replaceFirst('https', 'http'), 'OpenStreetMap'),
      isFalse,
    );
    expect(
      validMapSource('https://tiles.example.invalid/{z}/{x}/{y}', 'Provider'),
      isTrue,
    );
    expect(
      validMapSource('https://tiles.example.invalid/{z}', 'Provider'),
      isFalse,
    );
    expect(
      validMapSource('https://tiles.example.invalid/{z}/{x}/{y}', '  '),
      isFalse,
    );
  });
}
