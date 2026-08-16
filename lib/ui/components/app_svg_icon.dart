import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Renders a SIP BUMIL SVG icon while preserving its original palette.
class AppSvgIcon extends StatelessWidget {
  const AppSvgIcon(
    this.name, {
    super.key,
    this.width,
    this.height,
    this.size,
    this.semanticLabel,
    this.fit = BoxFit.contain,
    this.opacity = 1,
    this.colorFilter,
  }) : assert(opacity >= 0 && opacity <= 1);

  static const assetDirectory = 'assets/icons/sip_bumil';

  final String name;
  final double? width;
  final double? height;
  final double? size;
  final String? semanticLabel;
  final BoxFit fit;
  final double opacity;
  final ColorFilter? colorFilter;

  String get assetPath => '$assetDirectory/$name.svg';

  @override
  Widget build(BuildContext context) {
    final dimension = size ?? 24;
    final picture = SvgPicture.asset(
      assetPath,
      width: width ?? dimension,
      height: height ?? dimension,
      fit: fit,
      semanticsLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
      colorFilter: colorFilter,
    );
    return opacity == 1 ? picture : Opacity(opacity: opacity, child: picture);
  }
}
