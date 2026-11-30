import 'package:flutter/material.dart';

import '../theme.dart';

/// Placeholder mark until PilahPanen has a real logo: a teal rounded square with a leaf.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: Brand.teal, borderRadius: BorderRadius.circular(size * 0.28)),
      child: Icon(Icons.eco, color: Colors.white, size: size * 0.62),
    );
  }
}
