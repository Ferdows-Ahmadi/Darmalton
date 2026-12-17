import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Android system Back is independent from in-app arrows. Registered above the
/// Navigator so a deep link, a tab and a pushed page use the same exit window.
class AndroidHomeBack extends StatefulWidget {
  const AndroidHomeBack({
    required this.navigator,
    required this.messenger,
    required this.atHome,
    required this.goHome,
    required this.prompt,
    required this.child,
    super.key,
  });

  final GlobalKey<NavigatorState> navigator;
  final GlobalKey<ScaffoldMessengerState> messenger;
  final bool Function() atHome;
  final VoidCallback goHome;
  final String prompt;
  final Widget child;

  static bool get enabled =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool handleNavigation(NavigationNotification event) {
    // A root-level page can also handle Back, even without a route to pop.
    SystemNavigator.setFrameworkHandlesBack(true);
    return true;
  }

  @override
  State<AndroidHomeBack> createState() => _AndroidHomeBackState();
}

class _AndroidHomeBackState extends State<AndroidHomeBack>
    with WidgetsBindingObserver {
  static const window = Duration(seconds: 2);
  int writes = 0;
  Timer? armed;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? notice;

  @override
  void initState() {
    super.initState();
    if (AndroidHomeBack.enabled) WidgetsBinding.instance.addObserver(this);
  }

  void disarm() {
    armed?.cancel();
    armed = null;
    notice?.close();
    notice = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) disarm();
  }

  @override
  Future<bool> didPopRoute() async {
    final nav = widget.navigator.currentState;
    if (!mounted || nav == null) return false;
    if (writes != 0) return true;
    bool blocked = false;
    bool modal = false;
    nav.popUntil((route) {
      if (route is! PopupRoute) return true;
      modal = true;
      blocked = route.popDisposition == RoutePopDisposition.doNotPop;
      return blocked;
    });
    if (blocked) return true;
    final home = widget.atHome();
    if (home && !modal && (armed?.isActive ?? false)) {
      disarm();
      await SystemNavigator.pop();
      return true;
    }
    disarm();
    FocusManager.instance.primaryFocus?.unfocus();
    if (!home) widget.goHome();
    armed = Timer(window, disarm);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || armed?.isActive != true) return;
      final messenger = widget.messenger.currentState;
      messenger?.removeCurrentSnackBar();
      notice = messenger?.showSnackBar(
        SnackBar(content: Text(widget.prompt), duration: window),
      );
    });
    WidgetsBinding.instance.scheduleFrame();
    return true;
  }

  @override
  void dispose() {
    armed?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Listener(onPointerDown: (_) => disarm(), child: widget.child);
}

/// In-flight writes retain their original route guard, including when the
/// Android dispatcher handles Back before the individual page does.
class SavingPopScope extends StatefulWidget {
  const SavingPopScope({
    required this.saving,
    required this.canPop,
    this.onPopInvokedWithResult,
    required this.child,
    super.key,
  });
  final bool saving, canPop;
  final PopInvokedWithResultCallback<Object?>? onPopInvokedWithResult;
  final Widget child;
  @override
  State<SavingPopScope> createState() => _SavingPopScopeState();
}

class _SavingPopScopeState extends State<SavingPopScope> {
  _AndroidHomeBackState? gate;
  @override
  void initState() {
    super.initState();
    gate = context.findAncestorStateOfType<_AndroidHomeBackState>();
    if (widget.saving) gate?.writes++;
  }

  @override
  void didUpdateWidget(SavingPopScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.saving != widget.saving && gate != null) {
      gate!.writes += widget.saving ? 1 : -1;
    }
  }

  @override
  void dispose() {
    if (widget.saving) gate?.writes--;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: widget.canPop,
    onPopInvokedWithResult: widget.onPopInvokedWithResult,
    child: widget.child,
  );
}
