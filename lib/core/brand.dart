import 'package:flutter/material.dart';

const kBrandAsset = 'assets/brand/talvo_app.png';

/// شعار Talvo كما هو — شفاف بالكامل.
/// بدون خلفية · بدون ألوان · بدون توهج · بدون قص.
class BrandLogo extends StatelessWidget {
  final double size;
  final double pad;
  final BoxFit fit;

  // معاملات قديمة موجودة في الاستدعاءات — نقبلها ونتجاهلها عمداً
  // عشان كل الملفات الحالية تشتغل بدون تعديل
  final double radius;
  final bool glow;
  final Color? plateColor;

  const BrandLogo({
    super.key,
    this.size = 72,
    this.pad = 0,
    this.fit = BoxFit.contain,
    this.radius = 0,
    this.glow = false,
    this.plateColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Padding(
        padding: EdgeInsets.all(pad),
        child: Image.asset(
          kBrandAsset,
          fit: fit,
          filterQuality: FilterQuality.high,
          // لو الملف مش موجود → مساحة فاضية شفافة (مش أيقونة بديلة)
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      ),
    );
  }
}