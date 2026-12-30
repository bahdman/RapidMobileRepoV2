import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/widgets/rapid_app_bar.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';

export 'package:rapid_app/core/theme/app_colors.dart';
export 'package:rapid_app/core/utils/snackbar_utils.dart';
export 'package:rapid_app/core/widgets/rapid_button.dart';

export 'format.dart';

extension MarketColors on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get pageColor =>
      isDark ? AppColors.darkScaffoldBg : AppColors.scaffoldBg;
  Color get cardColor => isDark ? AppColors.darkSurface : Colors.white;
  Color get raisedColor =>
      isDark ? AppColors.darkSurface2 : const Color(0xFFF3F6FA);
  Color get lineColor => isDark ? AppColors.darkBorder : AppColors.borderColor2;
  Color get textColor =>
      isDark ? AppColors.darkTextPrimary : const Color(0xFF1B1D21);
  Color get mutedColor =>
      isDark ? AppColors.darkTextSub : const Color(0xFF6B7280);

  /// [color] as a quiet background.
  Color tint(Color color) => color.withValues(alpha: isDark ? 0.2 : 0.1);
}

/// Colours with a meaning, dark enough to read on their own tint.
abstract final class Tone {
  static const info = AppColors.primary;
  static const good = Color(0xFF0E9F6E);
  static const warn = Color(0xFFD97706);
  static const bad = AppColors.tertiaryRed;
  static const quiet = Color(0xFF7B8494);
}

TextStyle textStyle(
  BuildContext context, {
  double size = 15,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? height,
}) => TextStyle(
  fontSize: size.sp,
  fontWeight: weight,
  color: color ?? context.textColor,
  // Set here, or each place inherits another spacing from the theme
  letterSpacing: 0,
  height: height ?? 1.3,
);

class Txt extends StatelessWidget {
  final String text;
  final double size;
  final FontWeight weight;
  final Color? color;
  final TextAlign? align;
  final int? maxLines;
  final double? height;

  const Txt(
    this.text, {
    super.key,
    this.size = 15,
    this.weight = FontWeight.w400,
    this.color,
    this.align,
    this.maxLines,
    this.height,
  });

  const Txt.title(this.text, {super.key, this.align, this.maxLines, this.color})
    : size = 18,
      weight = FontWeight.w700,
      height = null;

  const Txt.strong(
    this.text, {
    super.key,
    this.size = 15,
    this.align,
    this.maxLines,
    this.color,
  }) : weight = FontWeight.w600,
       height = null;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: align,
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    style: textStyle(
      context,
      size: size,
      weight: weight,
      color: color,
      height: height,
    ),
  );
}

/// Secondary text.
class Muted extends StatelessWidget {
  final String text;
  final double size;
  final TextAlign? align;
  final int? maxLines;

  const Muted(
    this.text, {
    super.key,
    this.size = 13.5,
    this.align,
    this.maxLines,
  });

  @override
  Widget build(BuildContext context) => Txt(
    text,
    size: size,
    color: context.mutedColor,
    align: align,
    maxLines: maxLines,
    height: 1.4,
  );
}

Widget gap(double size) => SizedBox(height: size.h, width: size.w);

/// Text that is tapped. Without padding at the sides, so it lines up with what
/// is above it.
class TextAction extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color color;
  const TextAction(
    this.text, {
    super.key,
    required this.onTap,
    this.icon,
    this.color = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8.r),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 10.h),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18.w, color: color),
              SizedBox(width: 6.w),
            ],
            Flexible(child: Txt.strong(text, size: 14, color: color)),
          ],
        ),
      ),
    ),
  );
}

class MarketScaffold extends StatelessWidget {
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? bottom;
  final bool showBack;

  const MarketScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.bottom,
    this.showBack = true,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageColor,
    appBar: RapidAppBar(
      title: title,
      actions: actions,
      showBackButton: showBack,
      onLeadingPressed: () => Navigator.of(context).maybePop(),
    ),
    body: body,
    bottomNavigationBar: bottom == null ? null : BottomBar(child: bottom!),
  );
}

/// Holds the main action where the thumb is, above the keyboard.
class BottomBar extends StatelessWidget {
  final Widget child;
  const BottomBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Container(
      decoration: BoxDecoration(
        color: context.cardColor,
        border: Border(top: BorderSide(color: context.lineColor)),
      ),
      child: SafeArea(
        top: false,
        minimum: EdgeInsets.only(bottom: 12.h),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 4.h),
          child: child,
        ),
      ),
    ),
  );
}

class MarketCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final EdgeInsets? padding;

  const MarketCard({
    super.key,
    required this.child,
    this.onTap,
    this.color,
    this.borderColor,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18.r);
    return Padding(
      padding: EdgeInsets.only(bottom: 12.h),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            // Only under plain cards. It would show through a tint.
            if (color == null && !context.isDark)
              const BoxShadow(
                color: Color(0x0A101828),
                blurRadius: 14,
                offset: Offset(0, 4),
              ),
          ],
        ),
        child: Material(
          color: color ?? context.cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color:
                  borderColor ??
                  context.lineColor.withValues(alpha: context.isDark ? 1 : 0.7),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: padding ?? EdgeInsets.all(16.w),
              child: SizedBox(width: double.infinity, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final String? action;
  final VoidCallback? onAction;

  const SectionTitle(this.text, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: 14.h, bottom: 10.h),
    child: Row(
      children: [
        Expanded(child: Txt(text, size: 17, weight: FontWeight.w700)),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: EdgeInsets.fromLTRB(12.w, 4.h, 0, 4.h),
              child: Txt.strong(action!, size: 14, color: AppColors.primary),
            ),
          ),
      ],
    ),
  );
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const Pill(this.text, {super.key, this.color = Tone.info, this.icon});

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
    decoration: BoxDecoration(
      color: context.tint(color),
      borderRadius: BorderRadius.circular(100.r),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14.sp, color: color),
          SizedBox(width: 4.w),
        ],
        Flexible(
          child: Txt(
            text,
            size: 12.5,
            weight: FontWeight.w600,
            color: color,
            maxLines: 1,
          ),
        ),
      ],
    ),
  );
}

/// A round icon on its own tint.
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconBadge(
    this.icon, {
    super.key,
    this.color = Tone.info,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: size.w,
    height: size.w,
    decoration: BoxDecoration(
      color: context.tint(color),
      shape: BoxShape.circle,
    ),
    child: Icon(icon, color: color, size: (size * 0.5).w),
  );
}

class Note extends StatelessWidget {
  final String text;
  final String? title;
  final Color color;
  final IconData icon;
  final Widget? action;

  const Note(
    this.text, {
    super.key,
    this.title,
    this.color = Tone.info,
    this.icon = Icons.info_outline_rounded,
    this.action,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: EdgeInsets.only(bottom: 12.h),
    padding: EdgeInsets.all(14.w),
    decoration: BoxDecoration(
      // Plain information stays quiet, so a warning stands out
      color: color.withValues(
        alpha: (context.isDark ? 0.2 : 0.1) * (color == Tone.info ? 0.6 : 1),
      ),
      borderRadius: BorderRadius.circular(14.r),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 20.w),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null) ...[Txt.strong(title!), gap(4)],
              Txt(text, size: 13.5, height: 1.45),
              if (action != null) ...[gap(8), action!],
            ],
          ),
        ),
      ],
    ),
  );
}

/// An icon, a title, an optional second line and a chevron.
class LinkRow extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? color;
  final Widget? trailing;

  const LinkRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.color,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 22.w, color: color ?? AppColors.primary),
            SizedBox(width: 14.w),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt.strong(title, color: color),
                if (subtitle != null) ...[gap(3), Muted(subtitle!, size: 13)],
              ],
            ),
          ),
          SizedBox(width: 8.w),
          trailing ??
              Icon(
                Icons.chevron_right_rounded,
                color: context.mutedColor,
                size: 22.w,
              ),
        ],
      ),
    ),
  );
}

/// [LinkRow]s in one card with lines between them.
class RowGroup extends StatelessWidget {
  final List<Widget> children;
  const RowGroup({super.key, required this.children});

  @override
  Widget build(BuildContext context) => MarketCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0)
            Divider(
              height: 1,
              indent: 16.w,
              endIndent: 16.w,
              color: context.lineColor.withValues(alpha: 0.7),
            ),
          child,
        ],
      ],
    ),
  );
}

/// A label on the left and its value on the right.
class ValueRow extends StatelessWidget {
  final String label;
  final String value;
  final bool strong;
  const ValueRow(this.label, this.value, {super.key, this.strong = false});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: 6.h),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        // The value takes what is left and ends at the edge, so values line up
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 160.w),
          child: strong ? Txt.strong(label) : Muted(label, size: 14),
        ),
        SizedBox(width: 16.w),
        Expanded(
          child: Txt(
            value,
            size: strong ? 16 : 14.5,
            weight: strong ? FontWeight.w700 : FontWeight.w500,
            align: TextAlign.end,
          ),
        ),
      ],
    ),
  );
}

class Rating extends StatelessWidget {
  /// Null until there are 3 reviews.
  final double? average;
  final int count;
  const Rating({super.key, required this.average, required this.count});

  @override
  Widget build(BuildContext context) {
    final average = this.average;
    if (average == null) {
      return Pill(count == 0 ? 'New' : 'New · ${plural2(count)}');
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, size: 18.w, color: AppColors.tertiaryOrange),
        SizedBox(width: 2.w),
        Txt.strong(average.toStringAsFixed(1), size: 14),
        SizedBox(width: 4.w),
        Muted('($count)', size: 13),
      ],
    );
  }

  static String plural2(int count) => '$count review${count == 1 ? '' : 's'}';
}

class Stars extends StatelessWidget {
  final int value;
  final double size;
  final ValueChanged<int>? onChanged;
  const Stars(this.value, {super.key, this.size = 18, this.onChanged});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 1; i <= 5; i++)
        Semantics(
          button: onChanged != null,
          label: '$i star${i == 1 ? '' : 's'}',
          child: GestureDetector(
            onTap: onChanged == null ? null : () => onChanged!(i),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: EdgeInsets.all(onChanged == null ? 0 : 6.w),
              child: Icon(
                i <= value ? Icons.star_rounded : Icons.star_outline_rounded,
                size: size.w,
                color: i <= value ? AppColors.tertiaryOrange : Tone.quiet,
              ),
            ),
          ),
        ),
    ],
  );
}

class Loading extends StatelessWidget {
  const Loading({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    physics: const NeverScrollableScrollPhysics(),
    padding: EdgeInsets.all(20.w),
    children: [
      for (final height in const <double>[130, 96, 96, 160]) Skeleton(height),
    ],
  );
}

class Skeleton extends StatelessWidget {
  final double height;
  const Skeleton(this.height, {super.key});

  @override
  Widget build(BuildContext context) =>
      Container(
            height: height.h,
            margin: EdgeInsets.only(bottom: 12.h),
            decoration: BoxDecoration(
              color: context.isDark
                  ? AppColors.darkSurface
                  : const Color(0xFFEBEEF2),
              borderRadius: BorderRadius.circular(18.r),
            ),
          )
          .animate(onPlay: (controller) => controller.repeat())
          .shimmer(
            duration: 1200.ms,
            color: context.isDark ? Colors.white10 : Colors.white70,
          );
}

/// Says what is missing or wrong, and offers a way on.
class EmptyView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? text;
  final String? action;
  final VoidCallback? onAction;
  final Color color;

  const EmptyView({
    super.key,
    required this.icon,
    required this.title,
    this.text,
    this.action,
    this.onAction,
    this.color = Tone.info,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: 28.w, vertical: 40.h),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconBadge(icon, color: color, size: 72),
        gap(16),
        Txt.title(title, align: TextAlign.center),
        if (text != null) ...[
          gap(8),
          Muted(text!, size: 14.5, align: TextAlign.center),
        ],
        if (action != null) ...[
          gap(20),
          RapidButton(
            text: action!,
            onPressed: onAction,
            width: null,
            height: 48,
            padding: EdgeInsets.symmetric(horizontal: 28.w),
          ),
        ],
      ],
    ),
  );
}

class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorView({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: EmptyView(
        icon: Icons.cloud_off_rounded,
        color: Tone.warn,
        title: "That didn't load",
        text: message,
        action: 'Try again',
        onAction: onRetry,
      ),
    ),
  );
}

/// One option in a list of choices.
class ChoiceTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  const ChoiceTile({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: MarketCard(
      onTap: onTap,
      color: selected ? context.tint(AppColors.primary) : null,
      borderColor: selected ? AppColors.primary : null,
      padding: EdgeInsets.all(14.w),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 24.w,
              color: selected ? AppColors.primary : context.mutedColor,
            ),
            SizedBox(width: 12.w),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt.strong(title),
                if (subtitle != null) ...[gap(3), Muted(subtitle!, size: 13)],
              ],
            ),
          ),
          if (badge != null) ...[SizedBox(width: 8.w), Pill(badge!)],
          SizedBox(width: 8.w),
          Icon(
            selected
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            color: selected ? AppColors.primary : context.lineColor,
            size: 22.w,
          ),
        ],
      ),
    ),
  );
}

/// Short options that wrap over several lines.
class ChoiceChips<T> extends StatelessWidget {
  final Map<T, String> options;
  final T? value;
  final ValueChanged<T> onChanged;

  /// On one line that scrolls, up to the edges of the screen.
  final bool oneLine;

  const ChoiceChips({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.oneLine = false,
  });

  /// Options whose value is their position in [labels].
  static ChoiceChips<int> indexed({
    required List<String> labels,
    required int? value,
    required ValueChanged<int> onChanged,
  }) => ChoiceChips<int>(
    options: labels.asMap(),
    value: value,
    onChanged: onChanged,
  );

  @override
  Widget build(BuildContext context) => oneLine
      ? SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(spacing: 8.w, children: _chips(context)),
        )
      : Wrap(spacing: 8.w, runSpacing: 8.h, children: _chips(context));

  List<Widget> _chips(BuildContext context) => [
    for (final entry in options.entries)
      Semantics(
        selected: entry.key == value,
        button: true,
        child: GestureDetector(
          onTap: () => onChanged(entry.key),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
            decoration: BoxDecoration(
              color: entry.key == value ? AppColors.primary : context.cardColor,
              borderRadius: BorderRadius.circular(100.r),
              border: Border.all(
                color: entry.key == value
                    ? AppColors.primary
                    : context.lineColor,
              ),
            ),
            child: Txt(
              entry.value,
              size: 14,
              weight: FontWeight.w500,
              color: entry.key == value ? Colors.white : null,
            ),
          ),
        ),
      ),
  ];
}

/// Two or three views of the same list.
class SegmentBar extends StatelessWidget {
  final List<String> labels;
  final int value;
  final ValueChanged<int> onChanged;
  const SegmentBar({
    super.key,
    required this.labels,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(4.w),
    decoration: BoxDecoration(
      color: context.isDark ? AppColors.darkSurface : const Color(0xFFEBEEF2),
      borderRadius: BorderRadius.circular(100.r),
    ),
    child: Row(
      children: [
        for (final (index, label) in labels.indexed)
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(index),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: EdgeInsets.symmetric(vertical: 10.h),
                decoration: BoxDecoration(
                  color: index == value
                      ? (context.isDark ? AppColors.darkSurface2 : Colors.white)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(100.r),
                ),
                child: Txt(
                  label,
                  size: 14,
                  weight: index == value ? FontWeight.w600 : FontWeight.w500,
                  color: index == value ? null : context.mutedColor,
                  align: TextAlign.center,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
