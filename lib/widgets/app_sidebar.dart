import 'package:flutter/material.dart';

class AppSidebar extends StatelessWidget {
  const AppSidebar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _green = Color(0xFF38D66B);

  @override
  Widget build(BuildContext context) {
    const navItems = <(IconData, String)>[
      (Icons.home_rounded, 'Home'),
      (Icons.download_rounded, 'Downloads'),
      (Icons.dns_rounded, 'Servers'),
      (Icons.extension_rounded, 'Mods'),
      (Icons.settings_rounded, 'Settings'),
    ];

    return Container(
      width: 256,
      decoration: const BoxDecoration(
        color: Color(0xFF0E0E0E),
        border: Border(right: BorderSide(color: Color(0xFF242424))),
      ),
      padding: const EdgeInsets.fromLTRB(0, 18, 0, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  color: const Color(0xFF1A1A1A),
                  child: const Text('R', style: TextStyle(color: _green, fontWeight: FontWeight.w900, fontSize: 20)),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'retroneone',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white54, size: 20),
              ],
            ),
          ),
          const SizedBox(height: 28),
          for (var i = 0; i < navItems.length; i++)
            _SidebarNavItem(
              icon: navItems[i].$1,
              label: navItems[i].$2,
              active: selectedIndex == i,
              onTap: () => onSelected(i),
            ),
          const Spacer(),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: Text(
              'SWARGAM LAUNCHER',
              style: TextStyle(
                color: Colors.white30,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: active ? Colors.white : Colors.transparent, width: 4)),
          color: active ? Colors.white.withValues(alpha: 0.04) : Colors.transparent,
        ),
        padding: const EdgeInsets.only(left: 14, right: 18),
        child: Row(
          children: [
            Icon(icon, color: active ? Colors.white : Colors.white54, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? Colors.white : Colors.white60,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
