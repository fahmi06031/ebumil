import 'package:flutter/material.dart';

abstract final class AppShadows {
  static const soft = [
    BoxShadow(color: Color(0x0D2B1F58), blurRadius: 24, offset: Offset(0, 8)),
  ];
  static const shell = [
    BoxShadow(color: Color(0x142B1F58), blurRadius: 32, offset: Offset(0, 12)),
  ];
}
