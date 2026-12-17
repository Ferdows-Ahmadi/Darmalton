import 'medical_preferences.dart';
import '../../presentation/v2/stitch_symbols.dart';
import '../../presentation/v2/workflow_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/api_client.dart';
import '../../core/home_back.dart';
import '../../core/models.dart';
import '../../core/phone_number.dart';
import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';
import 'account_components.dart';
import 'account_copy.dart';

class ProfileEditScreen extends ConsumerStatefulWidget {
  const ProfileEditScreen({super.key});
  @override
  ConsumerState<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends ConsumerState<ProfileEditScreen> {
  final form = GlobalKey<FormState>();
  final first = TextEditingController();
  final last = TextEditingController();
  final phone = TextEditingController();
  final errors = <String, String>{};
  String? owner;
  bool hydrating = false;
  bool saving = false;
  bool photoBusy = false;
  String? failure;

  @override
  void initState() {
    super.initState();
    first.addListener(() => changed('first_name'));
    last.addListener(() => changed('last_name'));
    phone.addListener(() => changed('phone'));
    ref.listenManual(authProvider, (_, next) {
      final user = next.isLoading || next.hasError ? null : next.value;
      if (owner == user?.id) return;
      hydrating = true;
      owner = user?.id;
      first.text = user?.firstName ?? '';
      last.text = user?.lastName ?? '';
      phone.text = user?.phone ?? '';
      errors.clear();
      failure = null;
      hydrating = false;
    }, fireImmediately: true);
  }

  void changed(String field) {
    if (!hydrating && mounted) {
      setState(() {
        errors.remove(field);
        failure = null;
      });
    }
  }

  @override
  void dispose() {
    first.dispose();
    last.dispose();
    phone.dispose();
    super.dispose();
  }

  String? normalizedPhone() {
    try {
      return normalizeAfghanPhone(phone.text, allowBlank: true);
    } on FormatException {
      return null;
    }
  }

  bool valid() =>
      first.text.trim().runes.length <= 150 &&
      last.text.trim().runes.length <= 150 &&
      normalizedPhone() != null;

  bool dirty(User user) =>
      first.text.trim() != user.firstName ||
      last.text.trim() != user.lastName ||
      normalizedPhone() != (user.phone ?? '');

  void back() {
    if (saving) return;
    context.canPop() ? context.pop() : context.go('/profile');
  }

  Future<void> editAvatar(User user) async {
    if (photoBusy) return;
    final copy = AccountCopy.of(context);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(StitchSymbols.photoLibrary),
              title: Text(copy.t('انتخاب از گالری', 'Choose from gallery')),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            ListTile(
              leading: const Icon(StitchSymbols.photoCamera),
              title: Text(copy.t('گرفتن عکس', 'Take a photo')),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            if (user.avatarRevision != null)
              ListTile(
                leading: const Icon(StitchSymbols.delete),
                title: Text(copy.t('حذف عکس', 'Remove photo')),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null ||
        !mounted ||
        ref.read(authProvider).value?.id != user.id) {
      return;
    }
    setState(() => photoBusy = true);
    try {
      if (choice == 'remove') {
        await ref.read(authProvider.notifier).updateAvatar(null);
      } else {
        final photo = await ImagePicker().pickImage(
          source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 1024,
          maxHeight: 1024,
          imageQuality: 88,
        );
        if (photo == null ||
            !mounted ||
            ref.read(authProvider).value?.id != user.id) {
          return;
        }
        final bytes = await photo.readAsBytes();
        if (!mounted || ref.read(authProvider).value?.id != user.id) return;
        await ref.read(authProvider.notifier).updateAvatar(bytes);
      }
    } catch (_) {
      if (mounted && ref.read(authProvider).value?.id == user.id) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              copy.t(
                'عکس ذخیره نشد. یک تصویر دیگر را انتخاب کنید و دوباره تلاش کنید.',
                'The photo could not be saved. Choose another image and try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => photoBusy = false);
    }
  }

  String fieldError(String code, AccountCopy copy) => switch (code) {
    'phoneUsed' => copy.phoneUsed,
    'phone' => copy.invalidPhone,
    'length' => copy.nameTooLong,
    _ => copy.fieldError,
  };

  Future<void> save() async {
    final user = ref.read(authProvider).value;
    if (saving ||
        user == null ||
        user.id != owner ||
        !valid() ||
        !dirty(user) ||
        form.currentState?.validate() != true) {
      return;
    }
    setState(() {
      saving = true;
      failure = null;
      errors.clear();
    });
    FocusScope.of(context).unfocus();
    try {
      await ref
          .read(authProvider.notifier)
          .updateProfile(
            firstName: first.text.trim(),
            lastName: last.text.trim(),
            phone: normalizedPhone()!,
          );
      if (!mounted || ref.read(authProvider).value?.id != user.id) return;
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go('/profile');
      }
    } on ApiException catch (error) {
      if (!mounted || ref.read(authProvider).value?.id != user.id) return;
      if (error.statusCode == 401) {
        await ref.read(authProvider.notifier).sessionExpired();
        return;
      }
      setState(() {
        for (final entry in error.fields.entries) {
          if (!{'first_name', 'last_name', 'phone'}.contains(entry.key)) {
            continue;
          }
          final message = '${entry.value}'.toLowerCase();
          errors[entry.key] = entry.key == 'phone'
              ? (message.contains('unique') || message.contains('already')
                    ? 'phoneUsed'
                    : 'phone')
              : (message.contains('150') || message.contains('characters')
                    ? 'length'
                    : 'field');
        }
        if (errors.isEmpty) {
          failure = error.statusCode == null ? 'offline' : 'failed';
        }
      });
    } catch (_) {
      if (mounted && ref.read(authProvider).value?.id == user.id) {
        setState(() => failure = 'failed');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final user = auth.isLoading || auth.hasError ? null : auth.value;
    final copy = AccountCopy.of(context);
    InputDecoration decoration(String label, IconData icon, {String? helper}) =>
        InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          helperText: helper,
          prefixIcon: Icon(icon, color: V2.of(context).muted, size: 16),
          filled: true,
          fillColor: V2.of(context).surface,
          labelStyle: V2.text(12, color: V2.of(context).muted),
          helperStyle: V2.text(10.5, color: V2.of(context).muted),
          errorStyle: V2.text(11, color: V2.of(context).danger),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 9,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: V2.of(context).line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: V2.of(context).action),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: V2.of(context).danger),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: V2.of(context).danger),
          ),
        );
    Widget nameField(
      TextEditingController controller,
      String field,
      String label,
      IconData icon,
    ) => TextFormField(
      key: Key('account-$field'),
      controller: controller,
      enabled: !saving,
      textInputAction: TextInputAction.next,
      style: V2.text(14, color: V2.of(context).ink),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      forceErrorText: errors[field] == null
          ? null
          : fieldError(errors[field]!, copy),
      decoration: decoration(label, icon),
      validator: (value) =>
          (value ?? '').trim().runes.length > 150 ? copy.nameTooLong : null,
    );
    return SavingPopScope(
      saving: saving,
      canPop: !saving && context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !saving) back();
      },
      child: Scaffold(
        backgroundColor: V2.of(context).surface,
        appBar: WorkflowHeader(
          copy.edit,
          height: 60,
          onBack: back,
          backEnabled: !saving,
          backKey: const Key('account-back'),
        ),
        bottomNavigationBar: user == null
            ? null
            : ColoredBox(
                color: V2.of(context).panel,
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: SizedBox(
                    height: 44,
                    child: FilledButton(
                      key: const Key('account-save'),
                      style: FilledButton.styleFrom(
                        disabledBackgroundColor: V2.of(context).tint,
                        disabledForegroundColor: V2.of(context).deepTintInk,
                      ),
                      onPressed: !saving && valid() && dirty(user)
                          ? save
                          : null,
                      child: saving
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox.square(
                                  dimension: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(copy.saving),
                              ],
                            )
                          : Text(copy.save),
                    ),
                  ),
                ),
              ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: auth.isLoading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                  children: [
                    if (auth.hasError) ...[
                      Text(copy.loadFailed, style: V2.of(context).text(13)),
                      TextButton(
                        onPressed: () => ref.invalidate(authProvider),
                        child: Text(copy.retry),
                      ),
                    ] else if (user == null)
                      const AccountGuest(destination: '/settings/profile')
                    else ...[
                      Center(
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: V2.of(context).line),
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: V2.of(context).tint,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: AccountAvatar(user: user, size: 80),
                                ),
                              ),
                            ),
                            Positioned(
                              right: -2,
                              bottom: -6,
                              child: IconButton(
                                tooltip: copy.t(
                                  'تغییر عکس پروفایل',
                                  'Change profile photo',
                                ),
                                onPressed: photoBusy
                                    ? null
                                    : () => editAvatar(user),
                                style: IconButton.styleFrom(
                                  backgroundColor: V2.of(context).panel,
                                  foregroundColor: V2.of(context).action,
                                ),
                                icon: photoBusy
                                    ? const SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        StitchSymbols.photoCamera,
                                        size: 16,
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Center(
                        child: TextButton(
                          onPressed: photoBusy ? null : () => editAvatar(user),
                          child: Text(
                            copy.t(
                              'تغییر یا حذف تصویر پروفایل',
                              'Change or remove profile photo',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: V2.of(context).panel,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: V2.of(context).line),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Form(
                            key: form,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 13,
                                      backgroundColor: V2.of(context).tint,
                                      foregroundColor: V2.of(context).action,
                                      child: Icon(
                                        Icons.person_outline_rounded,
                                        size: 15,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        copy.t(
                                          'اطلاعات شخصی',
                                          'Personal information',
                                        ),
                                        style: V2.text(
                                          14,
                                          weight: FontWeight.w700,
                                          color: V2.of(context).ink,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: nameField(
                                        first,
                                        'first_name',
                                        copy.firstName,
                                        Icons.person_outline_rounded,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: nameField(
                                        last,
                                        'last_name',
                                        copy.lastName,
                                        Icons.badge_outlined,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  key: const Key('account-phone'),
                                  controller: phone,
                                  enabled: !saving,
                                  keyboardType: TextInputType.phone,
                                  textDirection: TextDirection.ltr,
                                  textInputAction: TextInputAction.done,
                                  style: V2.text(14, color: V2.of(context).ink),
                                  autovalidateMode:
                                      AutovalidateMode.onUserInteraction,
                                  forceErrorText: errors['phone'] == null
                                      ? null
                                      : fieldError(errors['phone']!, copy),
                                  decoration: decoration(
                                    copy.phone,
                                    Icons.phone_outlined,
                                    helper: copy.phoneOptional,
                                  ),
                                  validator: (_) => normalizedPhone() == null
                                      ? copy.invalidPhone
                                      : null,
                                ),
                                const SizedBox(height: 14),
                                if (user.email.isNotEmpty)
                                  TextFormField(
                                    key: ValueKey(
                                      'account-email-${user.id}-${user.email}',
                                    ),
                                    initialValue: user.email,
                                    readOnly: true,
                                    textDirection: TextDirection.ltr,
                                    style: V2.text(
                                      14,
                                      color: V2.of(context).ink,
                                    ),
                                    decoration: decoration(
                                      copy.email,
                                      StitchSymbols.mail,
                                      helper: copy.emailReadOnly,
                                    ),
                                  ),
                                MedicalPreferences(
                                  key: ValueKey(user.id),
                                  owner: user.id,
                                ),
                                if (failure != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: Text(
                                      failure == 'offline'
                                          ? copy.offline
                                          : copy.failed,
                                      style: V2.text(
                                        12,
                                        color: failure == 'offline'
                                            ? V2.of(context).muted
                                            : V2.of(context).danger,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}
