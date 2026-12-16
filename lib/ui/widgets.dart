import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/fmt.dart';
import '../core/models.dart';
import '../core/theme.dart';
import 'charts.dart';

class Glass extends StatelessWidget {
  final Widget child;
  final double blur;
  const Glass({super.key, required this.child, this.blur = 18});
  @override
  Widget build(BuildContext context) => ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: child,
        ),
      );
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Gradient? gradient;
  final Color? border;
  final VoidCallback? onTap;
  const Panel({super.key, required this.child,
      this.padding = const EdgeInsets.all(16), this.gradient,
      this.border, this.onTap});
  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: gradient ??
            LinearGradient(colors: [
              T.surface.withOpacity(.94), T.surface2.withOpacity(.72)],
              begin: Alignment.topRight, end: Alignment.bottomLeft),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border ?? T.line.withOpacity(.9)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(.22),
              blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(borderRadius: BorderRadius.circular(20), onTap: onTap, child: box),
    );
  }
}

class StatTile extends StatelessWidget {
  final String label, value;
  final String? sub;
  final IconData icon;
  final Color color;
  final List<double>? spark;
  final VoidCallback? onTap;
  final bool wide;
  const StatTile({super.key, required this.label, required this.value,
      required this.icon, required this.color, this.sub, this.spark,
      this.onTap, this.wide = false});
  @override
  Widget build(BuildContext context) => Panel(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
        border: color.withOpacity(.32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 30, height: 30, alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  color.withOpacity(.30), color.withOpacity(.10)]),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: color.withOpacity(.35))),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(label,
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: T.ts(11, c: T.dim, w: FontWeight.w700, h: 1.2))),
          ]),
          const SizedBox(height: 10),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
            child: Text(value, style: T.ts(wide ? 23 : 20,
                w: FontWeight.w900, tabular: true, h: 1.1))),
          if (sub != null) ...[
            const SizedBox(height: 3),
            Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: T.ts(10.5, c: color, w: FontWeight.w700)),
          ],
          if (spark != null && spark!.length > 1) ...[
            const SizedBox(height: 8),
            Spark(spark!, color, height: 26),
          ],
        ]),
      );
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String? hint;
  final Widget? action;
  const SectionTitle(this.title, {super.key, this.hint, this.action});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10, top: 4),
        child: Row(children: [
          Container(width: 3, height: 17,
              decoration: BoxDecoration(color: T.azure,
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: T.ts(15, w: FontWeight.w800)),
            if (hint != null) Text(hint!, style: T.ts(10.5, c: T.faint, w: FontWeight.w600)),
          ])),
          if (action != null) action!,
        ]),
      );
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  final bool solid;
  const Pill(this.text, this.color, {super.key, this.icon, this.solid = false});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
        decoration: BoxDecoration(
          color: solid ? color : color.withOpacity(.15),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: color.withOpacity(solid ? 1 : .45))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 11,
              color: solid ? Colors.white : color), const SizedBox(width: 4)],
          Text(text, style: T.ts(10.5, w: FontWeight.w800,
              c: solid ? Colors.white : color)),
        ]),
      );
}

class StatusPill extends StatelessWidget {
  final Invoice inv;
  final DateTime today;
  const StatusPill(this.inv, this.today, {super.key});
  @override
  Widget build(BuildContext context) {
    if (inv.isPaid) return const Pill('مدفوعة', T.mint, icon: Icons.check_circle_rounded);
    if (inv.isOverdue(today)) {
      return Pill('متأخر ${inv.overdueDays(today)}ي', T.coral, icon: Icons.warning_amber_rounded);
    }
    if (inv.due == today) return const Pill('اليوم', T.amber, icon: Icons.today_rounded);
    if (inv.isPartial) return const Pill('جزئية', T.violet, icon: Icons.pie_chart_rounded);
    return const Pill('معلقة', T.cyan, icon: Icons.schedule_rounded);
  }
}

class EmptyView extends StatelessWidget {
  final String title, hint;
  final IconData icon;
  final Widget? action;
  const EmptyView({super.key, required this.title, this.hint = '',
      this.icon = Icons.inbox_rounded, this.action});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 74, height: 74, alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  T.azure.withOpacity(.18), T.violet.withOpacity(.10)]),
                shape: BoxShape.circle,
                border: Border.all(color: T.line)),
              child: Icon(icon, size: 32, color: T.azure),
            ),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: T.ts(15, w: FontWeight.w800)),
            if (hint.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(hint, textAlign: TextAlign.center,
                  style: T.ts(12, c: T.dim, w: FontWeight.w500)),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ]),
        ),
      );
}

class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorView({super.key, required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(26),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded, size: 44, color: T.coral),
            const SizedBox(height: 14),
            Text('تعذّر تحميل البيانات', style: T.ts(15, w: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center,
                style: T.ts(12, c: T.dim, w: FontWeight.w500)),
            const SizedBox(height: 18),
            FilledButton.icon(onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('إعادة المحاولة')),
          ]),
        ),
      );
}

class LoadingView extends StatelessWidget {
  final String label;
  const LoadingView({super.key, this.label = 'جاري التحميل…'});
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(width: 34, height: 34,
              child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(height: 14),
          Text(label, style: T.ts(12.5, c: T.dim, w: FontWeight.w700)),
        ]),
      );
}

class SkeletonList extends StatelessWidget {
  final int count;
  const SkeletonList({super.key, this.count = 6});
  @override
  Widget build(BuildContext context) => ListView.separated(
        padding: const EdgeInsets.all(16),
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => TweenAnimationBuilder<double>(
          tween: Tween(begin: .25, end: .7),
          duration: Duration(milliseconds: 700 + i * 90),
          builder: (_, v, __) => Container(
            height: 82,
            decoration: BoxDecoration(
              color: T.surface.withOpacity(v),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: T.line.withOpacity(.6))),
          ),
        ),
      );
}

class InvoiceCard extends StatelessWidget {
  final Invoice inv;
  final DateTime today;
  final VoidCallback onTap;
  final bool selected;
  final bool selecting;
  final VoidCallback? onLongPress;
  final bool watched;
  const InvoiceCard({super.key, required this.inv, required this.today,
      required this.onTap, this.selected = false, this.selecting = false,
      this.onLongPress, this.watched = false});
  @override
  Widget build(BuildContext context) {
    final accent = inv.isPaid ? T.mint : (inv.isOverdue(today) ? T.coral : T.azure);
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
      border: selected ? T.azure : accent.withOpacity(.28),
      gradient: selected
          ? LinearGradient(colors: [T.azure.withOpacity(.20), T.surface2])
          : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (selecting) ...[
            Icon(selected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                color: selected ? T.azure : T.faint, size: 20),
            const SizedBox(width: 9),
          ],
          Container(
            width: 34, height: 34, alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [
                accent.withOpacity(.28), accent.withOpacity(.08)]),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: accent.withOpacity(.35))),
            child: Icon(inv.isPaid ? Icons.task_alt_rounded : Icons.receipt_long_rounded,
                size: 17, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(inv.customerName,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: T.ts(13.5, w: FontWeight.w800))),
              if (watched) const Icon(Icons.star_rounded, size: 15, color: T.amber),
            ]),
            const SizedBox(height: 2),
            Text('${inv.number} · ${dateShort(inv.date)}',
                style: T.ts(10.5, c: T.faint, w: FontWeight.w600, tabular: true)),
          ])),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(money0(inv.total, symbol: false),
                style: T.ts(15, w: FontWeight.w900, tabular: true)),
            Text('ج.م', style: T.ts(9.5, c: T.faint, w: FontWeight.w700)),
          ]),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Stack(children: [
            Container(height: 5, color: T.line.withOpacity(.55)),
            FractionallySizedBox(
              widthFactor: inv.total <= 0 ? 0 : (inv.paid / inv.total).clamp(0.0, 1.0),
              child: Container(height: 5,
                decoration: const BoxDecoration(gradient: LinearGradient(
                    colors: [T.mint, Color(0xFF80F0D2)]))),
            ),
          ]),
        ),
        const SizedBox(height: 9),
        Row(children: [
          StatusPill(inv, today),
          const SizedBox(width: 6),
          if (!inv.isPaid)
            Pill('متبقي ${compact(inv.remaining)}', T.coral)
          else
            Pill(inv.paymentLabel, T.dim),
          const Spacer(),
          if (inv.lastPayment != null)
            Text('آخر دفعة ${dateShort(inv.lastPayment)}',
                style: T.ts(10, c: T.cyan, w: FontWeight.w700)),
        ]),
      ]),
    );
  }
}

Future<V?> sheet<V>(BuildContext context, {required Widget child, String? title}) {
  return showModalBottomSheet<V>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withOpacity(.62),
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: .88, minChildSize: .5, maxChildSize: .97, expand: false,
      builder: (_, sc) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [T.ink2, T.surface.withOpacity(.98)],
              begin: Alignment.topCenter, end: Alignment.bottomCenter),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border.all(color: T.line),
        ),
        child: Column(children: [
          const SizedBox(height: 10),
          Container(width: 42, height: 4,
              decoration: BoxDecoration(color: T.faint.withOpacity(.6),
                  borderRadius: BorderRadius.circular(3))),
          if (title != null) Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
            child: Row(children: [
              Expanded(child: Text(title, style: T.ts(16, w: FontWeight.w800))),
              IconButton(onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded, size: 20), color: T.dim),
            ]),
          ),
          Expanded(child: child),
        ]),
      ),
    ),
  );
}

void toast(BuildContext context, String msg,
    {Color color = T.mint, String? actionLabel, VoidCallback? onAction, IconData? icon}) {
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    duration: Duration(seconds: actionLabel == null ? 2 : 4),
    backgroundColor: T.surface2,
    content: Row(children: [
      Icon(icon ?? Icons.check_circle_rounded, size: 18, color: color),
      const SizedBox(width: 10),
      Expanded(child: Text(msg, style: T.ts(12.5, w: FontWeight.w700))),
    ]),
    action: actionLabel == null ? null : SnackBarAction(
      label: actionLabel!, textColor: T.azure, onPressed: onAction ?? () {}),
  ));
}

Future<void> copyExport(BuildContext context, String csv, String filename) async {
  await Clipboard.setData(ClipboardData(text: csv));
  HapticFeedback.mediumImpact();
  if (!context.mounted) return;
  await sheet<void>(context, title: 'تصدير · $filename',
    child: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
        child: Panel(
          padding: const EdgeInsets.all(13),
          border: T.mint.withOpacity(.4),
          child: Row(children: [
            const Icon(Icons.copy_all_rounded, color: T.mint, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(
              'تم نسخ الملف بالكامل للحافظة. الصقه في Excel أو Google Sheets أو أي تطبيق ملاحظات.',
              style: T.ts(12, c: T.dim, w: FontWeight.w600))),
          ]),
        ),
      ),
      Expanded(child: Container(
        margin: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: T.ink,
            borderRadius: BorderRadius.circular(16), border: Border.all(color: T.line)),
        child: Scrollbar(
          child: SingleChildScrollView(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(csv,
                  style: T.ts(10.5, c: T.dim, w: FontWeight.w500, tabular: true)),
            ),
          ),
        ),
      )),
    ]));
}

class ChipRow extends StatelessWidget {
  final List<(String, String)> options;
  final String value;
  final ValueChanged<String> onChanged;
  final Color color;
  const ChipRow({super.key, required this.options, required this.value,
      required this.onChanged, this.color = T.azure});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 36,
        child: Scrollbar(
          thickness: 3,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            itemCount: options.length,
            separatorBuilder: (_, __) => const SizedBox(width: 7),
            itemBuilder: (_, i) {
              final (v, label) = options[i];
              final on = v == value;
              return GestureDetector(
                onTap: () { HapticFeedback.selectionClick(); onChanged(v); },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: on ? LinearGradient(colors: [color, color.withOpacity(.65)]) : null,
                    color: on ? null : T.surface2.withOpacity(.8),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: on ? color : T.line)),
                  child: Text(label, style: T.ts(11.5, w: FontWeight.w800,
                      c: on ? Colors.white : T.dim)),
                ),
              );
            },
          ),
        ),
      );
}

class MiniField extends StatelessWidget {
  final String label;
  final Widget child;
  const MiniField({super.key, required this.label, required this.child});
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: T.ts(10, c: T.faint, w: FontWeight.w800)),
          const SizedBox(height: 5),
          child,
        ],
      );
}

class DropdownBox<V> extends StatelessWidget {
  final V value;
  final List<(V, String)> items;
  final ValueChanged<V> onChanged;
  final double height;
  const DropdownBox({super.key, required this.value, required this.items,
      required this.onChanged, this.height = 40});
  @override
  Widget build(BuildContext context) => Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: T.ink2.withOpacity(.9),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: T.line)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<V>(
            value: value, isExpanded: true,
            dropdownColor: T.surface2,
            borderRadius: BorderRadius.circular(14),
            icon: const Icon(Icons.expand_more_rounded, size: 18, color: T.dim),
            style: T.ts(12, w: FontWeight.w700),
            items: items.map((e) => DropdownMenuItem<V>(
                value: e.$1, child: Text(e.$2, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { if (v != null) onChanged(v); },
          ),
        ),
      );
}

class LabeledSwitch extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  const LabeledSwitch({super.key, required this.label,
      required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => onChanged(!value),
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: value ? T.azure.withOpacity(.12) : T.surface2.withOpacity(.6),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: value ? T.azure.withOpacity(.5) : T.line)),
          child: Row(children: [
            Expanded(child: Text(label,
                style: T.ts(11, w: FontWeight.w700, c: value ? T.text : T.dim))),
            Transform.scale(scale: .72,
              child: Switch(value: value, onChanged: onChanged)),
          ]),
        ),
      );
}

class SliderField extends StatelessWidget {
  final String label;
  final double value, min, max;
  final int? divisions;
  final String Function(double)? fmt;
  final ValueChanged<double> onChanged;
  const SliderField({super.key, required this.label, required this.value,
      required this.onChanged, this.min = 0, this.max = 1,
      this.divisions, this.fmt});
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Expanded(child: Text(label,
                style: T.ts(10, c: T.faint, w: FontWeight.w800))),
            Text(fmt?.call(value) ?? value.toStringAsFixed(2),
                style: T.ts(10.5, c: T.azure, w: FontWeight.w800, tabular: true)),
          ]),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14)),
            child: Slider(value: value.clamp(min, max), min: min, max: max,
                divisions: divisions, onChanged: onChanged),
          ),
        ],
      );
}