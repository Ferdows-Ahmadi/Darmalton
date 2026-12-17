import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../core/api_client.dart';
import '../../core/home_back.dart';
import '../../core/form_validation.dart';
import '../../core/strings.dart';
import '../../core/app_settings.dart' show localCacheProvider;
import '../../core/models.dart';
import '../../core/phone_number.dart';
import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/motion.dart';
import 'address_components.dart';
import 'address_copy.dart';
import 'address_location.dart';
import 'address_map_screen.dart';
import 'address_selector.dart' show deleteSavedAddress;

class AddressEditorScreen extends ConsumerStatefulWidget {
  const AddressEditorScreen({
    this.address,
    this.initialLatitude,
    this.initialLongitude,
    super.key,
  });
  final Address? address;
  final double? initialLatitude, initialLongitude;
  @override
  ConsumerState<AddressEditorScreen> createState() =>
      _AddressEditorScreenState();
}

class _AddressEditorScreenState extends ConsumerState<AddressEditorScreen> {
  final form = GlobalKey<FormState>();
  final scroll = ScrollController();
  late final controllers = <String, TextEditingController>{
    for (final key in [
      'label',
      'recipient_name',
      'recipient_phone',
      'province',
      'city',
      'district',
      'street_address',
      'landmark',
      'delivery_instructions',
    ])
      key: TextEditingController(
        text: widget.address?.toJson()[key] as String? ?? '',
      ),
  };
  late bool defaultAddress = widget.address?.isDefault ?? false;
  late double? latitude = widget.initialLatitude ?? widget.address?.latitude;
  late double? longitude = widget.initialLongitude ?? widget.address?.longitude;
  bool saving = false, locating = false, saved = false;
  String? submitError, locationError;
  Map<String, String> errors = {};
  @override
  void dispose() {
    scroll.dispose();
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _map([LatLng? current]) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final point =
        current ??
        (latitude != null && longitude != null
            ? LatLng(latitude!, longitude!)
            : null);
    final selected = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(builder: (_) => AddressMapScreen(initial: point)),
    );
    if (selected == null || !mounted) return;
    setState(() {
      final user = ref.read(authProvider).value;
      if (controllers['recipient_name']!.text.trim().isEmpty && user != null) {
        controllers['recipient_name']!.text =
            '${user.firstName} ${user.lastName}'.trim();
      }
      latitude = selected.latitude;
      longitude = selected.longitude;
      locationError = null;
    });
  }

  Future<void> _locate() async {
    setState(() {
      locating = true;
      locationError = null;
    });
    try {
      final point = await ref.read(addressLocationProvider).current();
      if (!mounted || saving) return;
      setState(() => locating = false);
      await _map(point);
    } catch (error) {
      if (!mounted || saving) return;
      final copy = AddressCopy.of(context);
      setState(() {
        locating = false;
        locationError = error == AddressLocationFailure.denied
            ? copy.locationDenied
            : copy.locationUnavailable;
      });
    }
  }

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      errors = {};
      submitError = null;
    });
    if (!validateAndReveal(form.currentState!)) return;
    setState(() => saving = true);
    final data = <String, dynamic>{
      if (latitude != null && longitude != null)
        'recipient_name': controllers['recipient_name']!.text.trim()
      else
        for (final entry in controllers.entries)
          entry.key: entry.key == 'recipient_phone'
              ? normalizeAfghanPhone(entry.value.text)
              : entry.value.text.trim(),
      'country_code': widget.address?.countryCode.isNotEmpty == true
          ? widget.address!.countryCode
          : 'AF',
      'is_default': defaultAddress,
      'latitude': latitude?.toStringAsFixed(6),
      'longitude': longitude?.toStringAsFixed(6),
    };
    try {
      final api = ref.read(apiClientProvider);
      final response = widget.address == null
          ? await api.post<Map<String, dynamic>>('/addresses/', data: data)
          : await api.patch<Map<String, dynamic>>(
              '/addresses/${widget.address!.id}/',
              data: data,
            );
      final record = Address.fromJson(response.data!);
      // Cache the actual server response so the parent can show it immediately.
      final user = await ref.read(authProvider.future);
      if (user != null) {
        final cache = ref.read(localCacheProvider);
        final previous = await cache.readAddresses(user.id);
        await cache.writeAddresses(user.id, [
          record,
          for (final item in previous)
            if (item.id != record.id)
              record.isDefault && item.isDefault
                  ? Address.fromJson({...item.toJson(), 'is_default': false})
                  : item,
        ]);
      }
      ref.invalidate(addressesProvider);
      ref.invalidate(selectedAddressIdProvider);
      if (!mounted) return;
      setState(() => saved = true);
      await Future<void>.delayed(
        V2Motion.of(context, const Duration(milliseconds: 180)),
      );
      if (mounted) Navigator.pop(context);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        saving = false;
        final copy = AddressCopy.of(context);
        errors = {
          for (final entry in error.fields.entries)
            entry.key: copy.fieldIssue(entry.key, entry.value),
        };
        submitError =
            errors.isEmpty ||
                errors.keys.any((key) => !controllers.containsKey(key))
            ? (error.statusCode == 429
                  ? DariStrings.rateLimit(copy.language)
                  : copy.saveFailure)
            : null;
      });
      validateAndReveal(form.currentState!);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        saving = false;
        submitError = AddressCopy.of(context).saveFailure;
      });
    }
  }

  Widget _field(
    String key,
    IconData icon, {
    bool required = false,
    int? limit,
    int lines = 1,
  }) {
    final copy = AddressCopy.of(context);
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: V2.of(context).line),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        key: Key('address-field-$key'),
        controller: controllers[key],
        enabled: !saving,
        style: V2.text(14, color: V2.of(context).ink),
        textDirection: key == 'recipient_phone' || DariStrings.isEnglish
            ? TextDirection.ltr
            : Directionality.of(context),
        keyboardType: key == 'recipient_phone'
            ? TextInputType.phone
            : lines > 1
            ? TextInputType.multiline
            : TextInputType.text,
        minLines: lines,
        maxLines: lines == 1 ? 1 : 3,
        textInputAction: lines > 1
            ? TextInputAction.newline
            : TextInputAction.next,
        decoration: InputDecoration(
          labelText: copy.field(key),
          labelStyle: V2.text(13, color: V2.of(context).muted),
          filled: true,
          fillColor: V2.of(context).surface,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 15,
          ),
          prefixIcon: Icon(icon, size: 20, color: V2.of(context).muted),
          border: outline,
          enabledBorder: outline,
          focusedBorder: outline.copyWith(
            borderSide: BorderSide(color: V2.of(context).action),
          ),
          errorBorder: outline.copyWith(
            borderSide: BorderSide(color: V2.of(context).danger),
          ),
          focusedErrorBorder: outline.copyWith(
            borderSide: BorderSide(color: V2.of(context).danger),
          ),
          errorStyle: V2.text(12, color: V2.of(context).danger),
          errorMaxLines: 2,
        ),
        onChanged: (_) {
          if (errors.containsKey(key)) setState(() => errors.remove(key));
          if (key == 'label') setState(() {});
        },
        validator: (value) {
          if (errors.containsKey(key)) return errors[key];
          if (required && (value == null || value.trim().isEmpty)) {
            return copy.required;
          }
          if (limit != null && (value?.trim().length ?? 0) > limit) {
            return copy.tooLong(limit);
          }
          if (key == 'recipient_phone') {
            try {
              normalizeAfghanPhone(value ?? '');
            } on FormatException {
              return copy.invalidPhone;
            }
          }
          return null;
        },
      ),
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 12),
    child: Text(
      text,
      style: V2.text(15, color: V2.of(context).ink, weight: FontWeight.w600),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final copy = AddressCopy.of(context);
    final offline = ref.watch(offlineProvider);
    return SavingPopScope(
      saving: saving,
      canPop: !saving,
      child: Scaffold(
        backgroundColor: V2.of(context).surface,
        appBar: AddressHeader(
          title: widget.address == null ? copy.newTitle : copy.editTitle,
        ),
        bottomNavigationBar: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: FilledButton(
                key: const Key('address-save'),
                onPressed: saving || offline ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: V2.action,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: AnimatedSwitcher(
                  duration: V2Motion.of(context, V2Motion.quick),
                  child: Row(
                    key: ValueKey(
                      saved
                          ? 'saved'
                          : saving
                          ? 'saving'
                          : 'ready',
                    ),
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (saving && !saved)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                      if (saved) const Icon(Icons.check_rounded, size: 20),
                      if (saving) const SizedBox(width: 10),
                      Text(
                        saved
                            ? copy.saved
                            : saving
                            ? copy.saving
                            : copy.save,
                        style: V2.text(
                          16,
                          color: Colors.white,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Form(
              key: form,
              child: Container(
                decoration: BoxDecoration(
                  color: V2.of(context).panel,
                  borderRadius: V2.cardRadius,
                  border: Border.all(color: V2.of(context).line),
                ),
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _heading(copy.location),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: V2.of(context).ice,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            DariStrings.t(
                              'نقطه را روی نقشه انتخاب کنید یا آدرس را دستی بنویسید.',
                              'Choose a pin or enter a manual address.',
                              pashto:
                                  'په نقشه کې ځای وټاکئ یا پته په لاس ولیکئ.',
                            ),
                            style: V2.text(12, color: V2.of(context).muted),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            key: const Key('address-current-location'),
                            onPressed: saving || locating ? null : _locate,
                            icon: locating
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.my_location_rounded,
                                    size: 20,
                                  ),
                            label: Text(
                              locating ? copy.locating : copy.useLocation,
                            ),
                          ),
                          TextButton.icon(
                            key: const Key('address-open-map'),
                            onPressed: saving || locating ? null : () => _map(),
                            icon: const Icon(Icons.map_outlined, size: 20),
                            label: Text(copy.chooseMap),
                          ),
                          if (locationError != null)
                            Text(
                              locationError!,
                              key: const Key('address-location-error'),
                              style: V2.text(13, color: V2.of(context).body),
                            ),
                          if (latitude != null && longitude != null)
                            Row(
                              children: [
                                Icon(
                                  Icons.pin_drop_outlined,
                                  size: 20,
                                  color: V2.of(context).action,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        copy.locationSelected,
                                        style: V2.text(
                                          13,
                                          color: V2.of(context).ink,
                                        ),
                                      ),
                                      Text(
                                        '${latitude!.toStringAsFixed(6)}, ${longitude!.toStringAsFixed(6)}',
                                        textDirection: TextDirection.ltr,
                                        style: V2.text(
                                          12,
                                          color: V2.of(context).muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: copy.removeLocation,
                                  onPressed: saving
                                      ? null
                                      : () => setState(() {
                                          latitude = null;
                                          longitude = null;
                                        }),
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    if (latitude != null && longitude != null)
                      _field(
                        'recipient_name',
                        StitchSymbols.person,
                        required: true,
                        limit: 150,
                      )
                    else ...[
                      const SizedBox(height: 12),
                      _field('label', Icons.label_outline_rounded, limit: 50),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final label in [
                            'Home',
                            'Work',
                            'Family',
                            'Other',
                          ])
                            ChoiceChip(
                              label: Text(copy.label(label)),
                              selected:
                                  copy.label(controllers['label']!.text) ==
                                  copy.label(label),
                              selectedColor: V2.of(context).ice,
                              showCheckmark: false,
                              labelStyle: V2.text(
                                12,
                                color: V2.of(context).action,
                              ),
                              visualDensity: VisualDensity.compact,
                              onSelected: saving
                                  ? null
                                  : (_) => setState(
                                      () => controllers['label']!.text = copy
                                          .label(label),
                                    ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _heading(copy.contact),
                      LayoutBuilder(
                        builder: (_, constraints) {
                          final name = _field(
                                'recipient_name',
                                StitchSymbols.person,
                                required: true,
                                limit: 150,
                              ),
                              phone = _field(
                                'recipient_phone',
                                Icons.phone_outlined,
                                required: true,
                                limit: 32,
                              );
                          return constraints.maxWidth >= 300 &&
                                  MediaQuery.textScalerOf(context).scale(1) <=
                                      1.2
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: name),
                                    const SizedBox(width: 8),
                                    Expanded(child: phone),
                                  ],
                                )
                              : Column(children: [name, phone]);
                        },
                      ),
                      _heading(copy.addressSection),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _field(
                              'province',
                              Icons.map_outlined,
                              required: true,
                              limit: 100,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _field(
                              'city',
                              Icons.location_city_outlined,
                              required: true,
                              limit: 100,
                            ),
                          ),
                        ],
                      ),
                      _field('district', Icons.map_outlined, limit: 100),
                      _field(
                        'street_address',
                        Icons.home_outlined,
                        required: true,
                        lines: 2,
                      ),
                      _field('landmark', Icons.signpost_outlined),
                      _field(
                        'delivery_instructions',
                        Icons.notes_rounded,
                        lines: 2,
                      ),
                    ],
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: defaultAddress
                            ? V2.of(context).tint
                            : V2.of(context).surface,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              copy.setDefault,
                              style: V2.text(
                                14,
                                color: defaultAddress
                                    ? V2.of(context).success
                                    : V2.of(context).body,
                              ),
                            ),
                          ),
                          Switch(
                            key: const Key('address-set-default'),
                            value: defaultAddress,
                            activeTrackColor: V2.of(context).success,
                            onChanged: saving
                                ? null
                                : (value) =>
                                      setState(() => defaultAddress = value),
                          ),
                        ],
                      ),
                    ),
                    if (submitError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          submitError!,
                          style: V2.text(13, color: V2.of(context).danger),
                        ),
                      ),
                    if (offline)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          copy.offline,
                          style: V2.text(12, color: V2.of(context).muted),
                        ),
                      ),
                    if (widget.address != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: TextButton.icon(
                          key: const Key('address-delete'),
                          style: TextButton.styleFrom(
                            foregroundColor: V2.of(context).danger,
                          ),
                          onPressed: saving || offline
                              ? null
                              : () async {
                                  if (await deleteSavedAddress(
                                        context,
                                        ref,
                                        widget.address!,
                                      ) &&
                                      context.mounted) {
                                    Navigator.pop(context);
                                  }
                                },
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                          ),
                          label: Text(copy.delete),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
