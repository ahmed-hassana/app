import 'dart:math';
import 'package:flutter/material.dart';
import '../core/fmt.dart';
import '../core/theme.dart';
import '../core/models.dart';

class Series {
  final String name;
  final Color color;
  final List<double> values;
  final bool dashed;
  Series(this.name, this.color, this.values, {this.dashed = false});
}

// ── خلفية متحركة: شفق + حبيبات ──
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({super.key});
  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 26))..repeat();
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Positioned.fill(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [T.ink, Color(0xFF0A1120), T.ink],
              begin: Alignment.topCenter, end: Alignment.bottomCenter),
          ),
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(
              painter: _Aurora(_c.value),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
}

class _Aurora extends CustomPainter {
  final double t;
  _Aurora(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final a = t * 2 * pi;
    void blob(double cx, double cy, double r, Color c, double op) {
      final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
      canvas.drawCircle(
        Offset(cx, cy), r,
        Paint()
          ..shader = RadialGradient(colors: [c.withOpacity(op), c.withOpacity(0)])
              .createShader(rect),
      );
    }
    final w = size.width, h = size.height;
    blob(w * (0.18 + 0.10 * sin(a)), h * (0.10 + 0.05 * cos(a)), w * 0.85, T.azure, .26);
    blob(w * (0.92 + 0.06 * cos(a * .8)), h * (0.22 + 0.07 * sin(a * .7)), w * 0.70, T.violet, .20);
    blob(w * (0.55 + 0.14 * sin(a * .6)), h * (0.88 + 0.04 * cos(a * .9)), w * 0.80, T.mint, .12);
    blob(w * (0.05 + 0.08 * cos(a * 1.1)), h * (0.68 + 0.06 * sin(a)), w * 0.55, T.cyan, .10);
  }
  @override
  bool shouldRepaint(covariant _Aurora old) => old.t != t;
}

class GrainOverlay extends StatelessWidget {
  const GrainOverlay({super.key});
  @override
  Widget build(BuildContext context) => Positioned.fill(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(painter: _Grain(), child: const SizedBox.expand()),
          ),
        ),
      );
}

class _Grain extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = Random(7);
    final p = Paint()..color = Colors.white.withOpacity(.022);
    for (var i = 0; i < 900; i++) {
      canvas.drawRect(
        Rect.fromLTWH(r.nextDouble() * size.width, r.nextDouble() * size.height, 1, 1), p);
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ── sparkline صغير ──
class Spark extends StatelessWidget {
  final List<double> values;
  final Color color;
  final double height;
  const Spark(this.values, this.color, {super.key, this.height = 34});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: CustomPaint(painter: _SparkPainter(values, color),
            child: const SizedBox.expand()),
      );
}

class _SparkPainter extends CustomPainter {
  final List<double> v; final Color c;
  _SparkPainter(this.v, this.c);
  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    final mx = v.reduce(max), mn = v.reduce(min);
    final span = (mx - mn).abs() < 0.001 ? 1.0 : mx - mn;
    final dx = size.width / (v.length - 1);
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final x = i * dx;
      final y = size.height - ((v[i] - mn) / span) * (size.height - 4) - 2;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)..lineTo(0, size.height)..close();
    canvas.drawPath(fill, Paint()
      ..shader = LinearGradient(colors: [c.withOpacity(.34), c.withOpacity(0)],
          begin: Alignment.topCenter, end: Alignment.bottomCenter)
          .createShader(Offset.zero & size));
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke..strokeWidth = 2
      ..strokeCap = StrokeCap.round..color = c);
  }
  @override
  bool shouldRepaint(covariant _SparkPainter o) => o.v != v || o.c != c;
}

// ── الرسم الزمني التفاعلي ──
class TrendChart extends StatefulWidget {
  final List<Series> series;
  final List<DateTime> labels;
  final double height;
  final String kind; // area | line | bars
  final double smoothing;
  final double gridLines;
  final bool money;
  const TrendChart({
    super.key, required this.series, required this.labels,
    this.height = 220, this.kind = 'area', this.smoothing = .3,
    this.gridLines = 4, this.money = true,
  });
  @override
  State<TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<TrendChart> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 750))..forward();
  int? _hover;

  @override
  void didUpdateWidget(covariant TrendChart old) {
    super.didUpdateWidget(old);
    if (old.series != widget.series || old.kind != widget.kind) {
      _c.forward(from: 0);
    }
  }
  @override
  void dispose() { _c.dispose(); super.dispose(); }

  void _pick(double dx, double w) {
    final n = widget.labels.length;
    if (n == 0) return;
    const pad = 42.0;
    final usable = w - pad - 10;
    final i = (((dx - 10) / usable) * (n - 1)).round().clamp(0, n - 1);
    if (i != _hover) setState(() => _hover = i);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.labels.length;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: widget.height,
          child: n == 0
              ? Center(child: Text('لا بيانات', style: T.ts(12, c: T.faint)))
              : LayoutBuilder(builder: (ctx, cst) {
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => _pick(d.localPosition.dx, cst.maxWidth),
                    onHorizontalDragUpdate: (d) => _pick(d.localPosition.dx, cst.maxWidth),
                    onHorizontalDragEnd: (_) {},
                    onTapUp: (_) => Future.delayed(const Duration(seconds: 3),
                        () { if (mounted) setState(() => _hover = null); }),
                    child: AnimatedBuilder(
                      animation: _c,
                      builder: (_, __) => CustomPaint(
                        painter: _TrendPainter(
                          series: widget.series, labels: widget.labels,
                          kind: widget.kind, progress: Curves.easeOutCubic.transform(_c.value),
                          hover: _hover, smoothing: widget.smoothing,
                          gridLines: widget.gridLines,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  );
                }),
        ),
        const SizedBox(height: 8),
        if (_hover != null && _hover! < n)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: T.surface2, borderRadius: BorderRadius.circular(12),
              border: Border.all(color: T.line)),
            child: Row(children: [
              Text(dateShort(widget.labels[_hover!]),
                  style: T.ts(11.5, c: T.dim, w: FontWeight.w700)),
              const Spacer(),
              ...widget.series.map((s) => Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Row(children: [
                      Container(width: 8, height: 8,
                          decoration: BoxDecoration(color: s.color, shape: BoxShape.circle)),
                      const SizedBox(width: 5),
                      Text(
                        widget.money
                            ? compact(s.values[_hover!.clamp(0, s.values.length - 1)])
                            : qty(s.values[_hover!.clamp(0, s.values.length - 1)]),
                        style: T.ts(12, w: FontWeight.w800, tabular: true)),
                    ]),
                  )),
            ]),
          )
        else
          Wrap(spacing: 14, runSpacing: 6,
            children: widget.series.map((s) => Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 10, height: 3, decoration: BoxDecoration(
                  color: s.color, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 6),
              Text(s.name, style: T.ts(11, c: T.dim, w: FontWeight.w700)),
            ])).toList()),
      ]),
    );
  }
}

class _TrendPainter extends CustomPainter {
  final List<Series> series;
  final List<DateTime> labels;
  final String kind;
  final double progress, smoothing, gridLines;
  final int? hover;
  _TrendPainter({required this.series, required this.labels, required this.kind,
      required this.progress, required this.smoothing, required this.gridLines, this.hover});

  @override
  void paint(Canvas canvas, Size size) {
    if (labels.isEmpty) return;
    const left = 42.0, right = 10.0, top = 12.0, bottom = 24.0;
    final plot = Rect.fromLTRB(left, top, size.width - right, size.height - bottom);
    var mx = 0.0;
    for (final s in series) {
      for (final v in s.values) { if (v > mx) mx = v; }
    }
    if (mx <= 0) mx = 1;
    mx *= 1.15;

    final grid = Paint()..color = T.line.withOpacity(.55)..strokeWidth = 1;
    final steps = gridLines.round().clamp(2, 8);
    for (var i = 0; i <= steps; i++) {
      final y = plot.bottom - (plot.height * i / steps);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final tp = TextPainter(
        text: TextSpan(text: compact(mx * i / steps),
            style: T.ts(9, c: T.faint, w: FontWeight.w600, tabular: true)),
        textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(plot.left - tp.width - 6, y - tp.height / 2));
    }

    final n = labels.length;
    final dx = n == 1 ? plot.width : plot.width / (n - 1);
    double X(int i) => plot.left + (n == 1 ? plot.width / 2 : i * dx);
    double Y(double v) => plot.bottom - (v / mx) * plot.height * progress;

    if (kind == 'bars') {
      final groups = series.length;
      final slot = (n == 1 ? plot.width : dx) * .74;
      final bw = slot / groups;
      for (var si = 0; si < groups; si++) {
        final s = series[si];
        for (var i = 0; i < n && i < s.values.length; i++) {
          final x = X(i) - slot / 2 + si * bw;
          final h = (plot.bottom - Y(s.values[i])).clamp(0.0, plot.height);
          final r = RRect.fromRectAndRadius(
            Rect.fromLTWH(x, plot.bottom - h, bw * .86, h),
            const Radius.circular(4));
          canvas.drawRRect(r, Paint()
            ..shader = LinearGradient(colors: [s.color, s.color.withOpacity(.35)],
                begin: Alignment.topCenter, end: Alignment.bottomCenter)
                .createShader(Rect.fromLTWH(x, plot.bottom - h, bw, h.clamp(1, 999))));
        }
      }
    } else {
      for (final s in series) {
        if (s.values.isEmpty) continue;
        final path = Path();
        final pts = <Offset>[
          for (var i = 0; i < n && i < s.values.length; i++) Offset(X(i), Y(s.values[i]))
        ];
        path.moveTo(pts.first.dx, pts.first.dy);
        for (var i = 1; i < pts.length; i++) {
          final p0 = pts[i - 1], p1 = pts[i];
          if (smoothing <= 0.01) {
            path.lineTo(p1.dx, p1.dy);
          } else {
            final cx = (p0.dx + p1.dx) / 2;
            final t = smoothing.clamp(0.0, 1.0);
            path.cubicTo(cx - (cx - p0.dx) * (1 - t), p0.dy,
                cx + (p1.dx - cx) * (1 - t), p1.dy, p1.dx, p1.dy);
          }
        }
        if (kind == 'area') {
          final fill = Path.from(path)
            ..lineTo(pts.last.dx, plot.bottom)..lineTo(pts.first.dx, plot.bottom)..close();
          canvas.drawPath(fill, Paint()
            ..shader = LinearGradient(
                colors: [s.color.withOpacity(.36), s.color.withOpacity(.02)],
                begin: Alignment.topCenter, end: Alignment.bottomCenter)
                .createShader(plot));
        }
        final stroke = Paint()
          ..style = PaintingStyle.stroke..strokeWidth = s.dashed ? 1.8 : 2.6
          ..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round
          ..color = s.color.withOpacity(s.dashed ? .65 : 1);
        if (s.dashed) {
          for (final m in path.computeMetrics()) {
            var d = 0.0;
            while (d < m.length) {
              canvas.drawPath(m.extractPath(d, d + 5), stroke);
              d += 10;
            }
          }
        } else {
          canvas.drawPath(path, stroke);
        }
        if (!s.dashed && pts.isNotEmpty) {
          canvas.drawCircle(pts.last, 4, Paint()..color = s.color);
          canvas.drawCircle(pts.last, 8,
              Paint()..color = s.color.withOpacity(.22));
        }
      }
    }

    // محور التاريخ
    final ticks = n <= 4 ? n : 4;
    for (var i = 0; i < ticks; i++) {
      final idx = ((n - 1) * i / (ticks - 1)).round();
      final tp = TextPainter(
        text: TextSpan(text: dateShort(labels[idx]),
            style: T.ts(9, c: T.faint, w: FontWeight.w600)),
        textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset((X(idx) - tp.width / 2).clamp(0, size.width - tp.width),
          plot.bottom + 6));
    }

    if (hover != null && hover! < n) {
      final hx = X(hover!);
      canvas.drawLine(Offset(hx, plot.top), Offset(hx, plot.bottom),
          Paint()..color = T.text.withOpacity(.30)..strokeWidth = 1);
      for (final s in series) {
        if (hover! >= s.values.length) continue;
        final y = Y(s.values[hover!]);
        canvas.drawCircle(Offset(hx, y), 5.5, Paint()..color = T.ink);
        canvas.drawCircle(Offset(hx, y), 4, Paint()..color = s.color);
      }
    }
  }
  @override
  bool shouldRepaint(covariant _TrendPainter o) =>
      o.progress != progress || o.hover != hover || o.series != series ||
      o.kind != kind || o.smoothing != smoothing || o.gridLines != gridLines;
}

// ── دونات ──
class Donut extends StatefulWidget {
  final List<NamedValue> items;
  final String centerLabel, centerValue;
  final double size;
  const Donut({super.key, required this.items, required this.centerLabel,
      required this.centerValue, this.size = 168});
  @override
  State<Donut> createState() => _DonutState();
}

class _DonutState extends State<Donut> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  int? _sel;
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final total = widget.items.fold(0.0, (a, b) => a + b.value);
    return Row(children: [
      SizedBox(
        width: widget.size, height: widget.size,
        child: GestureDetector(
          onTapDown: (d) {
            final c = Offset(widget.size / 2, widget.size / 2);
            final v = d.localPosition - c;
            var ang = atan2(v.dy, v.dx) + pi / 2;
            if (ang < 0) ang += 2 * pi;
            var acc = 0.0;
            for (var i = 0; i < widget.items.length; i++) {
              final sw = total <= 0 ? 0 : widget.items[i].value / total * 2 * pi;
              if (ang >= acc && ang < acc + sw) { setState(() => _sel = i); return; }
              acc += sw;
            }
          },
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(
              painter: _DonutPainter(widget.items, Curves.easeOutCubic.transform(_c.value), _sel),
              child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_sel == null ? widget.centerLabel : widget.items[_sel!].label,
                    textAlign: TextAlign.center,
                    style: T.ts(10.5, c: T.dim, w: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(_sel == null ? widget.centerValue
                    : compact(widget.items[_sel!].value),
                    style: T.ts(19, w: FontWeight.w900, tabular: true)),
              ])),
            ),
          ),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < widget.items.length && i < 7; i++)
            GestureDetector(
              onTap: () => setState(() => _sel = _sel == i ? null : i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3.5),
                child: Row(children: [
                  Container(width: 9, height: 9, decoration: BoxDecoration(
                      color: T.chart[i % T.chart.length],
                      borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 7),
                  Expanded(child: Text(widget.items[i].label,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: T.ts(11.5, w: FontWeight.w700,
                          c: _sel == i ? T.text : T.dim))),
                  Text(total <= 0 ? '0%'
                      : '${(widget.items[i].value / total * 100).toStringAsFixed(0)}%',
                      style: T.ts(11, w: FontWeight.w800, tabular: true)),
                ]),
              ),
            ),
        ],
      )),
    ]);
  }
}

class _DonutPainter extends CustomPainter {
  final List<NamedValue> items; final double p; final int? sel;
  _DonutPainter(this.items, this.p, this.sel);
  @override
  void paint(Canvas canvas, Size size) {
    final total = items.fold(0.0, (a, b) => a + b.value);
    final c = Offset(size.width / 2, size.height / 2);
    final r = min(size.width, size.height) / 2 - 6;
    const thick = 20.0;
    canvas.drawCircle(c, r - thick / 2, Paint()
      ..style = PaintingStyle.stroke..strokeWidth = thick..color = T.line.withOpacity(.5));
    if (total <= 0) return;
    var start = -pi / 2;
    for (var i = 0; i < items.length; i++) {
      final sw = items[i].value / total * 2 * pi * p;
      final isSel = sel == i;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSel ? thick + 6 : thick
        ..strokeCap = StrokeCap.butt
        ..color = T.chart[i % T.chart.length].withOpacity(sel == null || isSel ? 1 : .32);
      canvas.drawArc(Rect.fromCircle(center: c, radius: r - thick / 2),
          start + .012, max(0, sw - .024), false, paint);
      start += sw;
    }
  }
  @override
  bool shouldRepaint(covariant _DonutPainter o) =>
      o.p != p || o.sel != sel || o.items != items;
}

// ── أعمدة أفقية مرتبة ──
class RankBars extends StatelessWidget {
  final List<NamedValue> items;
  final bool money;
  final Color color;
  const RankBars(this.items, {super.key, this.money = true, this.color = T.azure});
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Padding(padding: const EdgeInsets.all(18),
          child: Center(child: Text('لا بيانات في هذه الفترة',
              style: T.ts(12, c: T.faint))));
    }
    final mx = items.map((e) => e.value).reduce(max);
    return Column(children: [
      for (var i = 0; i < items.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 11),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 20, height: 20, alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: T.chart[i % T.chart.length].withOpacity(.16),
                  borderRadius: BorderRadius.circular(6)),
                child: Text('${i + 1}',
                    style: T.ts(10, w: FontWeight.w900,
                        c: T.chart[i % T.chart.length])),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(items[i].label,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: T.ts(12.5, w: FontWeight.w700))),
              Text(money ? money0(items[i].value) : qty(items[i].value),
                  style: T.ts(12.5, w: FontWeight.w800, tabular: true)),
            ]),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: mx <= 0 ? 0 : items[i].value / mx),
                duration: Duration(milliseconds: 500 + i * 70),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => Stack(children: [
                  Container(height: 7, color: T.line.withOpacity(.45)),
                  FractionallySizedBox(
                    widthFactor: v.clamp(0.0, 1.0),
                    child: Container(height: 7,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [
                          T.chart[i % T.chart.length],
                          T.chart[i % T.chart.length].withOpacity(.45)]))),
                  ),
                ]),
              ),
            ),
            if (items[i].extra > 0) ...[
              const SizedBox(height: 4),
              Text('${qty(items[i].extra)} ${items[i].hint}',
                  style: T.ts(10.5, c: T.faint, w: FontWeight.w600)),
            ],
          ]),
        ),
    ]);
  }
}