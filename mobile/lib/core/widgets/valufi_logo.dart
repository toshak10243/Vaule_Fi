import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Renders the official ValuFi Brand Kit wordmark or symbol SVG with theme awareness.
class ValuFiLogo extends StatelessWidget {
  const ValuFiLogo({
    super.key,
    this.width = 148,
    this.symbolOnly = false,
    this.forceDarkVariant,
  });

  final double width;
  final bool symbolOnly;
  final bool? forceDarkVariant;

  @override
  Widget build(BuildContext context) {
    final useDark =
        forceDarkVariant ?? Theme.of(context).brightness == Brightness.dark;

    final assetPath = switch ((symbolOnly, useDark)) {
      (true, true) => 'assets/branding/valufi_symbol_dark.svg',
      (true, false) => 'assets/branding/valufi_symbol_light.svg',
      (false, true) => 'assets/branding/valufi_logo_dark.svg',
      (false, false) => 'assets/branding/valufi_logo_light.svg',
    };

    return SvgPicture.asset(assetPath, width: width, semanticsLabel: 'ValuFi');
  }
}
