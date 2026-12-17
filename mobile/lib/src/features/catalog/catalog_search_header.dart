import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:go_router/go_router.dart';
import '../../core/strings.dart';
import '../../presentation/v2/bidi.dart';
import '../../presentation/v2/tokens.dart';

/// Catalog titles become an editable query in place, keeping more room for packs.
class CatalogSearchHeader extends StatelessWidget
    implements PreferredSizeWidget {
  const CatalogSearchHeader({
    required this.title,
    required this.fallback,
    required this.fieldKey,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.searchHint,
    this.actions = const [],
    super.key,
  });
  final String title, fallback;
  final Key fieldKey;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged, onSubmitted;
  final String? searchHint;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  Widget build(BuildContext context) {
    final query = controller;
    return AppBar(
      automaticallyImplyLeading: false,
      centerTitle: true,
      toolbarHeight: 52,
      titleSpacing: 0,
      backgroundColor: V2.of(context).surface,
      surfaceTintColor: Colors.transparent,
      leadingWidth: 46,
      leading: IconButton(
        key: const Key('listing-back'),
        tooltip: DariStrings.t('بازگشت', 'Back'),
        icon: const Icon(StitchSymbols.chevronLeft, size: 22),
        onPressed: () {
          final router = GoRouter.maybeOf(context);
          if (router != null) {
            router.canPop() ? router.pop() : router.go(fallback);
          } else {
            Navigator.maybePop(context);
          }
        },
      ),
      title: query == null
          ? Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: V2.text(
                15,
                weight: FontWeight.w700,
                color: V2.of(context).ink,
              ),
            )
          : ListenableBuilder(
              listenable: Listenable.merge([query, focusNode!]),
              builder: (context, _) {
                final editing = focusNode!.hasFocus || query.text.isNotEmpty;
                return TextField(
                  key: fieldKey,
                  focusNode: focusNode,
                  controller: query,
                  textDirection: searchTextDirection(
                    query.text,
                    Directionality.of(context),
                  ),
                  onChanged: onChanged,
                  textInputAction: TextInputAction.search,
                  onEditingComplete: () {},
                  onSubmitted: onSubmitted,
                  style: V2.text(
                    13,
                    weight: FontWeight.w600,
                    color: V2.of(context).ink,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: V2.of(context).panel,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: V2.of(context).line),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: V2.of(context).action),
                    ),
                    prefixIcon: Icon(
                      StitchSymbols.search,
                      color: V2.of(context).action,
                      size: 16,
                    ),
                    prefixIconConstraints: const BoxConstraints(minWidth: 36),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 11,
                    ),
                    hintText: editing ? (searchHint ?? title) : title,
                    hintStyle: V2.text(
                      13,
                      weight: editing ? FontWeight.w400 : FontWeight.w700,
                      color: editing
                          ? V2.of(context).muted
                          : V2.of(context).ink,
                    ),
                  ),
                );
              },
            ),
      actions: [
        if (query != null)
          ListenableBuilder(
            listenable: Listenable.merge([query, focusNode!]),
            builder: (context, _) {
              final editing = focusNode!.hasFocus || query.text.isNotEmpty;
              return IconButton(
                tooltip: editing
                    ? DariStrings.t('پاک کردن جستجو', 'Clear search')
                    : DariStrings.t('جستجو', 'Search'),
                onPressed: () {
                  if (editing) {
                    query.clear();
                    onChanged?.call('');
                    focusNode!.unfocus();
                  } else {
                    focusNode!.requestFocus();
                  }
                },
                icon: Icon(
                  editing ? Icons.close_rounded : Icons.search_rounded,
                  size: 22,
                ),
              );
            },
          ),
        ...actions,
      ],
    );
  }
}

class CatalogCartAction extends StatelessWidget {
  const CatalogCartAction({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('header-cart'),
    tooltip: DariStrings.t('سبد خرید', 'Cart'),
    onPressed: () => GoRouter.maybeOf(context)?.push('/cart'),
    icon: const Icon(StitchSymbols.shoppingBag, size: 21),
  );
}
