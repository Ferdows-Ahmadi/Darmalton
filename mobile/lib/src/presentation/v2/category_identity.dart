import 'package:flutter/material.dart';

/// Stable semantic identities, independent of API ordering and translations.
Color categoryAccent(String slug) => switch (slug) {
  'antibacterial' || 'anaerobic-bacteria' => const Color(0xFF316AA5),
  'antibiotic' || 'proton-pump-inhabitor-ppi' => const Color(0xFF735698),
  'iron-supplement' || 'iron-supplements' => const Color(0xFFAA5A48),
  'kidney-stones' || 'calcium-channel-blockers-ccbs' => const Color(0xFF237B83),
  'pain-relief' || 'appiteite' => const Color(0xFF936B25),
  'brain-improve' => const Color(0xFF6562A1),
  _ => const Color(0xFF447C58),
};
