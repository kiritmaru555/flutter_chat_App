import 'package:flutter/material.dart';
import 'calls_page.dart';
import 'camera_page.dart';
import 'settings_page.dart';
import 'Homepage.dart';

const Color accentColor = Color(0xFF59D6E8);
const Color borderColor = Color(0x33FFFFFF);

class BottomMenuBar extends StatelessWidget {
  final int currentIndex;

  const BottomMenuBar({super.key, required this.currentIndex});

  void _openPage(BuildContext context, int index) {
    if (index == currentIndex) return;

    Widget page;

    switch (index) {
      case 0:
        page = const HomePage();
        break;
      case 1:
        page = const CallsPage();
        break;
      case 2:
        page = const CameraPage();
        break;
      case 3:
        page = const SettingsPage();
        break;
      default:
        page = const SettingsPage();
    }

    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return _glassContainer(
      borderRadius: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          BottomBarIcon(
            icon: Icons.chat_bubble,
            active: currentIndex == 0,
            onTap: () => _openPage(context, 0),
          ),
          BottomBarIcon(
            icon: Icons.call,
            active: currentIndex == 1,
            onTap: () => _openPage(context, 1),
          ),
          BottomBarIcon(
            icon: Icons.camera_alt_outlined,
            active: currentIndex == 2,
            onTap: () => _openPage(context, 2),
          ),
          BottomBarIcon(
            icon: Icons.settings,
            active: currentIndex == 3,
            onTap: () => _openPage(context, 3),
          ),
        ],
      ),
    );
  }
}

class BottomBarIcon extends StatelessWidget {
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const BottomBarIcon({
    super.key,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: active
              ? accentColor.withOpacity(0.28)
              : Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withOpacity(0.18)),
        ),
        child: Icon(icon, color: Colors.white),
      ),
    );
  }
}

Widget _glassContainer({
  required Widget child,
  double borderRadius = 20,
  EdgeInsets padding = const EdgeInsets.all(12),
  Color color = const Color(0x1AFFFFFF),
}) {
  return Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: borderColor, width: 1.1),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.18),
          blurRadius: 18,
          offset: const Offset(0, 10),
        ),
      ],
    ),
    child: child,
  );
}
