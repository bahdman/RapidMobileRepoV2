import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/catalogue.dart';
import 'ui.dart';

class Field extends StatelessWidget {
  final String label;
  final String? hint;
  final Widget child;
  final bool optional;

  const Field({
    super.key,
    required this.label,
    required this.child,
    this.hint,
    this.optional = false,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: 20.h),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            style: textStyle(context, weight: FontWeight.w600),
            children: [
              if (optional)
                TextSpan(
                  text: '  Optional',
                  style: textStyle(
                    context,
                    size: 13,
                    color: context.mutedColor,
                  ),
                ),
            ],
          ),
        ),
        if (hint != null) ...[gap(4), Muted(hint!, size: 13)],
        gap(8),
        child,
      ],
    ),
  );
}

class Input extends StatelessWidget {
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboard;
  final int maxLines;
  final int? maxLength;
  final List<TextInputFormatter>? formatters;
  final String? prefix;
  final String? suffix;
  final ValueChanged<String>? onChanged;
  final TextCapitalization capitalization;
  final bool enabled;
  final bool autofocus;

  /// Keeps the text out of the keyboard's suggestions.
  final bool private;

  const Input(
    this.controller, {
    super.key,
    this.hint,
    this.keyboard,
    this.maxLines = 1,
    this.maxLength,
    this.formatters,
    this.prefix,
    this.suffix,
    this.onChanged,
    this.capitalization = TextCapitalization.sentences,
    this.enabled = true,
    this.autofocus = false,
    this.private = false,
  });

  /// Whole numbers or amounts.
  factory Input.number(
    TextEditingController controller, {
    Key? key,
    String? hint,
    String? prefix,
    String? suffix,
    bool decimals = false,
    int? maxLength,
    bool private = false,
    ValueChanged<String>? onChanged,
  }) => Input(
    controller,
    key: key,
    hint: hint,
    prefix: prefix,
    suffix: suffix,
    private: private,
    keyboard: TextInputType.numberWithOptions(decimal: decimals),
    formatters: [
      FilteringTextInputFormatter.allow(
        RegExp(decimals ? r'^\d*\.?\d{0,2}' : r'\d'),
      ),
      if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
    ],
    onChanged: onChanged,
  );

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14.r),
          borderSide: BorderSide(color: color, width: width),
        );
    return TextField(
      controller: controller,
      keyboardType: keyboard ?? (maxLines > 1 ? TextInputType.multiline : null),
      minLines: maxLines > 1 ? 3 : 1,
      maxLines: maxLines,
      maxLength: maxLength,
      // Only when it matters: near the end
      buildCounter:
          (
            context, {
            required currentLength,
            required isFocused,
            required maxLength,
          }) => maxLength == null || currentLength < maxLength * 0.8
          ? null
          : Muted('$currentLength/$maxLength', size: 12),
      inputFormatters: formatters,
      onChanged: onChanged,
      textCapitalization: capitalization,
      enabled: enabled,
      autofocus: autofocus,
      autocorrect: !private,
      enableSuggestions: !private,
      style: textStyle(context, size: 16),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: textStyle(context, color: context.mutedColor),
        prefixText: prefix,
        suffixText: suffix,
        filled: true,
        fillColor: context.cardColor,

        contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 15.h),
        border: border(context.lineColor),
        enabledBorder: border(context.lineColor),
        disabledBorder: border(context.lineColor),
        focusedBorder: border(AppColors.primary, 1.6),
      ),
    );
  }
}

/// Looks like an [Input], but opens a picker.
class PickerField extends StatelessWidget {
  final String? value;
  final String hint;
  final IconData icon;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  const PickerField({
    super.key,
    required this.value,
    required this.hint,
    required this.onTap,
    this.icon = Icons.expand_more_rounded,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: context.cardColor,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14.r),
      side: BorderSide(color: context.lineColor),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(14.r),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 15.h),
        child: Row(
          children: [
            Expanded(
              child: Txt(
                value ?? hint,
                size: value == null ? 15 : 16,
                color: value == null || onTap == null
                    ? context.mutedColor
                    : null,
              ),
            ),
            if (value != null && onClear != null)
              GestureDetector(
                onTap: onClear,
                child: Icon(
                  Icons.close_rounded,
                  color: context.mutedColor,
                  size: 20.w,
                ),
              )
            else
              Icon(icon, color: context.mutedColor, size: 22.w),
          ],
        ),
      ),
    ),
  );
}

/// A titled bottom sheet that stays above the keyboard.
Future<T?> showSheet<T>(
  BuildContext context, {
  required String title,
  String? text,
  required WidgetBuilder builder,
  bool isDismissible = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  useSafeArea: true,
  isDismissible: isDismissible,
  enableDrag: isDismissible,
  backgroundColor: Colors.transparent,
  builder: (context) => PopScope(
    canPop: isDismissible,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: BoxDecoration(
          color: context.pageColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20.w, 10.h, 20.w, 20.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40.w,
                    height: 4.h,
                    decoration: BoxDecoration(
                      color: context.lineColor,
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                  ),
                ),
                gap(20),
                Txt(title, size: 21, weight: FontWeight.w700),
                if (text != null) ...[gap(6), Muted(text, size: 14.5)],
                gap(18),
                Builder(builder: builder),
              ],
            ),
          ),
        ),
      ),
    ),
  ),
);

/// True when confirmed.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? text,
  required String yes,
  String no = 'Cancel',
  bool danger = false,
  Widget? extra,
}) async =>
    await showSheet<bool>(
      context,
      title: title,
      text: text,
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?extra,
          RapidButton(
            text: yes,
            backgroundColor: danger ? AppColors.tertiaryRed : null,
            onPressed: () => Navigator.pop(context, true),
          ),
          gap(10),
          RapidButton(
            text: no,
            isOutline: true,
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    ) ??
    false;

/// A button that shows progress until [onPressed] is done, and an error if it
/// fails.
class AsyncButton extends StatefulWidget {
  final String text;
  final Future<void> Function()? onPressed;
  final bool outline;
  final Color? color;
  final Widget? icon;
  final double height;

  const AsyncButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.outline = false,
    this.color,
    this.icon,
    this.height = 54,
  });

  @override
  State<AsyncButton> createState() => _AsyncButtonState();
}

class _AsyncButtonState extends State<AsyncButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } catch (e) {
      showGlobalSnackBar(errorText(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => RapidButton(
    text: widget.text,
    height: widget.height,
    isOutline: widget.outline,
    isLoading: _busy,
    icon: widget.icon,
    backgroundColor: widget.outline ? null : widget.color,
    textColor: widget.outline ? widget.color : null,
    onPressed: widget.onPressed == null ? null : _run,
  );
}

/// A day and time between [first] and [last]. Null when cancelled.
Future<DateTime?> pickDateTime(
  BuildContext context, {
  required DateTime first,
  required DateTime last,
  DateTime? initial,
}) async {
  final start = initial != null && initial.isAfter(first) ? initial : first;
  final day = await showDatePicker(
    context: context,
    firstDate: first,
    lastDate: last,
    initialDate: start,
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(start),
  );
  if (time == null) return null;
  final picked = DateTime(day.year, day.month, day.day, time.hour, time.minute);
  if (picked.isBefore(first) || picked.isAfter(last)) {
    showGlobalSnackBar(
      'Choose a time between ${dateTimeText(first)} and ${dateTimeText(last)}.',
      isError: true,
    );
    return null;
  }
  return picked;
}

/// Searches a list that the backend sends in pages of 50.
/// [notListed] is shown at the end and returns an item with an empty ID.
Future<NamedItem?> pickNamedItem(
  BuildContext context, {
  required String title,
  required Future<List<NamedItem>> Function(String search, int skip) load,
  bool canSearch = true,
  String? notListed,
}) => showModalBottomSheet<NamedItem>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  builder: (context) => FractionallySizedBox(
    heightFactor: 0.9,
    child: Container(
      decoration: BoxDecoration(
        color: context.pageColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
      ),
      child: _NamedItemList(
        title: title,
        load: load,
        canSearch: canSearch,
        notListed: notListed,
      ),
    ),
  ),
);

class _NamedItemList extends StatefulWidget {
  final String title;
  final Future<List<NamedItem>> Function(String search, int skip) load;
  final bool canSearch;
  final String? notListed;

  const _NamedItemList({
    required this.title,
    required this.load,
    required this.canSearch,
    required this.notListed,
  });

  @override
  State<_NamedItemList> createState() => _NamedItemListState();
}

class _NamedItemListState extends State<_NamedItemList> {
  final _search = TextEditingController();
  Timer? _typing;
  List<NamedItem> _items = [];
  bool _loading = true;
  bool _hasMore = false;
  String? _error;

  /// Tells answers to an earlier search apart.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    final generation = reset ? ++_generation : _generation;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) _items = [];
    });
    try {
      final page = await widget.load(_search.text.trim(), _items.length);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = [..._items, ...page];
        _hasMore = page.length >= 50;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final notListed = widget.notListed;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(20.w, 18.h, 8.w, 10.h),
          child: Row(
            children: [
              Expanded(
                child: Txt(widget.title, size: 20, weight: FontWeight.w700),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: context.mutedColor),
              ),
            ],
          ),
        ),
        if (widget.canSearch)
          Padding(
            padding: EdgeInsets.fromLTRB(20.w, 0, 20.w, 8.h),
            child: Input(
              _search,
              hint: 'Search',
              onChanged: (_) {
                _typing?.cancel();
                _typing = Timer(
                  const Duration(milliseconds: 350),
                  () => _load(reset: true),
                );
              },
            ),
          ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (scroll) {
              if (scroll.metrics.extentAfter < 300 && _hasMore && !_loading) {
                _load();
              }
              return false;
            },
            child: ListView(
              padding: EdgeInsets.only(
                bottom: 24.h + MediaQuery.viewInsetsOf(context).bottom,
              ),
              children: [
                for (final item in _items)
                  ListTile(
                    contentPadding: EdgeInsets.symmetric(horizontal: 20.w),
                    title: Txt(item.name, size: 16),
                    onTap: () => Navigator.pop(context, item),
                  ),
                if (_loading)
                  Padding(
                    padding: EdgeInsets.all(24.w),
                    child: const Center(child: CircularProgressIndicator()),
                  ),
                if (_error != null)
                  EmptyView(
                    icon: Icons.cloud_off_rounded,
                    color: Tone.warn,
                    title: _error!,
                    action: 'Try again',
                    onAction: _load,
                  ),
                if (!_loading && _error == null && _items.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(24.w),
                    child: const Muted(
                      'Nothing found.',
                      align: TextAlign.center,
                    ),
                  ),
                if (notListed != null && !_loading)
                  LinkRow(
                    icon: Icons.edit_outlined,
                    title: notListed,
                    onTap: () =>
                        Navigator.pop(context, const NamedItem('', '')),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
