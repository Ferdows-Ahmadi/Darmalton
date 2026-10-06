import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/phone_number.dart';
import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';
import '../cart/cart_components.dart' show CartColors;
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
          helperText: helper,
          prefixIcon: Icon(icon, color: V2.ink, size: 21),
          filled: true,
          fillColor: V2.surface,
          labelStyle: V2.text(12, color: V2.muted),
          helperStyle: V2.text(10.5, color: V2.muted),
          errorStyle: V2.text(11, color: CartColors.destructive),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 16,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: V2.line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: V2.action),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: CartColors.destructive),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: CartColors.destructive),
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
      style: V2.text(14, color: V2.ink),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      forceErrorText: errors[field] == null
          ? null
          : fieldError(errors[field]!, copy),
      decoration: decoration(label, icon),
      validator: (value) =>
          (value ?? '').trim().runes.length > 150 ? copy.nameTooLong : null,
    );
    return PopScope(
      canPop: !saving && context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !saving) back();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AccountHeader(back: back, enabled: !saving),
        body: SafeArea(
          top: false,
          child: auth.isLoading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                  children: [
                    Text(
                      copy.edit,
                      style: V2.text(
                        23,
                        color: V2.ink,
                        weight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      copy.editSubtitle,
                      style: V2.text(12.5, color: V2.muted),
                    ),
                    const SizedBox(height: 24),
                    if (auth.hasError) ...[
                      Text(copy.loadFailed, style: V2.text(13)),
                      TextButton(
                        onPressed: () => ref.invalidate(authProvider),
                        child: Text(copy.retry),
                      ),
                    ] else if (user == null)
                      const AccountGuest(destination: '/settings/profile')
                    else ...[
                      Center(child: AccountAvatar(user: user, size: 82)),
                      const SizedBox(height: 28),
                      Form(
                        key: form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            nameField(
                              first,
                              'first_name',
                              copy.firstName,
                              Icons.person_outline_rounded,
                            ),
                            const SizedBox(height: 14),
                            nameField(
                              last,
                              'last_name',
                              copy.lastName,
                              Icons.badge_outlined,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              key: const Key('account-phone'),
                              controller: phone,
                              enabled: !saving,
                              keyboardType: TextInputType.phone,
                              textDirection: TextDirection.ltr,
                              textInputAction: TextInputAction.done,
                              style: V2.text(14, color: V2.ink),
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
                                style: V2.text(14, color: V2.ink),
                                decoration: decoration(
                                  copy.email,
                                  Icons.mail_outline_rounded,
                                  helper: copy.emailReadOnly,
                                ),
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
                                        ? V2.muted
                                        : CartColors.destructive,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 28),
                            SizedBox(
                              height: 48,
                              child: FilledButton(
                                key: const Key('account-save'),
                                onPressed: !saving && valid() && dirty(user)
                                    ? save
                                    : null,
                                child: saving
                                    ? Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const SizedBox(
                                            width: 17,
                                            height: 17,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(copy.saving),
                                        ],
                                      )
                                    : Text(copy.save),
                              ),
                            ),
                          ],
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
