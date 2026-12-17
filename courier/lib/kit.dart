import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'controller.dart';
import 'models.dart';
import 'strings.dart';

const gap = SizedBox(height: 12), space = SizedBox(height: 20);
const edge = EdgeInsets.symmetric(horizontal: 18, vertical: 16);
const tnum = TextStyle(
  fontFeatures: [FontFeature.tabularFigures()],
  fontWeight: FontWeight.w700,
);
final radius = BorderRadius.circular(20);
final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(15));

class CourierStyle {
  const CourierStyle(this.dark);
  factory CourierStyle.of(BuildContext context) =>
      CourierStyle(Theme.of(context).brightness == Brightness.dark);
  final bool dark;
  Color get action => dark ? const Color(0xffeff3f5) : const Color(0xff202628);
  Color get canvas => dark ? const Color(0xff14181b) : const Color(0xfff7f8f9);
  Color get surface => dark ? const Color(0xff22282c) : Colors.white;
  Color get soft => dark ? const Color(0xff30373a) : const Color(0xffeef1f2);
  Color get ink => dark ? const Color(0xfff7f8f9) : const Color(0xff16191b);
  Color get muted => dark ? const Color(0xffbcc4c8) : const Color(0xff596165);
  Color get line => dark ? const Color(0xff41494d) : const Color(0xffe2e5e7);
  Color get success => dark ? const Color(0xff84dfac) : const Color(0xff196040);
  Color get successSurface =>
      dark ? const Color(0xff18382a) : const Color(0xffe3f2e8);
  TextStyle get type => TextStyle(color: ink, fontSize: 16, height: 1.45);
  TextStyle get bold =>
      type.copyWith(fontWeight: FontWeight.w700, fontSize: 17, height: 1.4);
  TextStyle get mutedType => type.copyWith(color: muted, fontSize: 14);
  ThemeData get theme => ThemeData(
    brightness: dark ? Brightness.dark : Brightness.light,
    useMaterial3: true,
    fontFamily: 'Vazirmatn',
    scaffoldBackgroundColor: canvas,
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: action,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: action,
          surface: surface,
          onPrimary: canvas,
          secondary: action,
          secondaryContainer: soft,
          onSecondaryContainer: action,
          onSurface: ink,
          outline: muted,
        ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 54),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: shape,
        textStyle: bold.copyWith(fontFamily: 'Vazirmatn'),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 50),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        side: BorderSide(color: line),
        shape: shape,
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: line),
      ),
    ),
    dividerTheme: DividerThemeData(color: line, space: 26),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: soft,
      height: 75,
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(
          fontFamily: 'Vazirmatn',
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    ),
  );
  Widget panel(
    List<Widget> children, {
    Color? color,
    EdgeInsets padding = edge,
    VoidCallback? tap,
  }) => Material(
    color: color ?? surface,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: radius,
      side: BorderSide(color: color == null ? line : Colors.transparent),
    ),
    child: InkWell(
      onTap: tap,
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
  Widget headed(String text, {Widget? action}) => Row(
    children: [
      Expanded(child: Text(text, style: bold)),
      ?action,
    ],
  );
  Widget stat(String title, String value, {bool strong = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Text(title, style: strong ? bold : mutedType),
        Text(
          value,
          textDirection: value.endsWith(' AFN') || value.startsWith('±')
              ? TextDirection.ltr
              : null,
          style: strong
              ? bold.copyWith(color: action)
              : tnum.copyWith(fontSize: 15),
        ),
      ],
    ),
  );
  Widget chip(String text, {bool good = false}) => DecoratedBox(
    decoration: BoxDecoration(
      color: good ? successSurface : soft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: good ? success : action,
        ),
      ),
    ),
  );
  Widget note(IconData icon, String text, {Color? color}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Icon(icon, size: 20, color: color ?? muted),
      ),
      const SizedBox(width: 9),
      Expanded(
        child: Text(text, style: mutedType.copyWith(color: color)),
      ),
    ],
  );
  Widget empty(String msg, IconData icon) => panel([
    gap,
    Icon(icon, size: 38, color: action),
    gap,
    Text(msg, textAlign: TextAlign.center, style: type),
    gap,
  ]);
  Widget orderHeader(Language l, Job j) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 5,
    children: [
      Text(j.number, style: bold, textDirection: TextDirection.ltr),
      chip(l.status(j.phase), good: j.tracking || j.state == 'DELIVERED'),
    ],
  );
}

Widget languagePicker(Dispatch c) => SegmentedButton<Language>(
  style: SegmentedButton.styleFrom(
    minimumSize: const Size(60, 48),
    padding: const EdgeInsets.symmetric(horizontal: 6),
  ),
  showSelectedIcon: false,
  segments: [
    for (final lang in Language.values)
      ButtonSegment(value: lang, label: Text(lang.label)),
  ],
  selected: {c.lang},
  onSelectionChanged: (v) => c.language(v.single),
);
String paymentName(Language l, Job j) => j.cod
    ? l.cash
    : j.method == 'BANK_TRANSFER'
    ? l.t('Bank transfer', 'انتقال بانکی', 'بانکي لېږد')
    : l.t('Electronic', 'الکترونیکی', 'برېښنايي');
Future<void> external(Dispatch c, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    /* No compatible application. */
  }
  c.report(Fault.unavailable);
}

String timeOf(DateTime when) => when.toIso8601String().substring(11, 16);
