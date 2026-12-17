import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

/// The Flutter SDK ships Pashto Material and Widgets translations, but no
/// Pashto Cupertino delegate. Supply the editing and navigation controls too.
class PashtoControlsDelegate
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const PashtoControlsDelegate();
  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ps';
  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      SynchronousFuture(const _Controls());
  @override
  bool shouldReload(PashtoControlsDelegate old) => false;
}

class _Controls extends DefaultCupertinoLocalizations {
  const _Controls();
  @override
  String get cutButtonLabel => 'پرې کول';
  @override
  String get copyButtonLabel => 'کاپي کول';
  @override
  String get pasteButtonLabel => 'نښلول';
  @override
  String get clearButtonLabel => 'پاکول';
  @override
  String get noSpellCheckReplacementsLabel => 'بدیل ونه موندل شو';
  @override
  String get selectAllButtonLabel => 'ټول وټاکئ';
  @override
  String get lookUpButtonLabel => 'ولټوئ';
  @override
  String get searchWebButtonLabel => 'په انټرنټ کې ولټوئ';
  @override
  String get shareButtonLabel => 'شریکول';
  @override
  String get searchTextFieldPlaceholderLabel => 'لټون';
  @override
  String get modalBarrierDismissLabel => 'تړل';
  @override
  String get menuDismissLabel => 'غورنۍ وتړئ';
  @override
  String get cancelButtonLabel => 'لغوه کول';
  @override
  String get backButtonLabel => 'شاته';
  @override
  String get todayLabel => 'نن';
  @override
  String get alertDialogLabel => 'خبرتیا';
  @override
  String tabSemanticsLabel({required int tabIndex, required int tabCount}) =>
      'له $tabCount څخه $tabIndex برخه';
  @override
  String get expansionTileExpandedHint => 'د تړلو لپاره دوه ځلې کېکاږئ';
  @override
  String get expansionTileCollapsedHint => 'د پرانیستلو لپاره دوه ځلې کېکاږئ';
  @override
  String get expansionTileExpandedTapHint => 'راټولول';
  @override
  String get expansionTileCollapsedTapHint => 'نور جزییات وښایئ';
  @override
  String get expandedHint => 'راټول شو';
  @override
  String get collapsedHint => 'پرانېستل شو';
}
