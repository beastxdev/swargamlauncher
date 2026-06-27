import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

class TitleBar extends StatelessWidget implements PreferredSizeWidget {
  const TitleBar({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(40);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      color: const Color(0xFF090D14),
      child: Row(
        children: [
          Expanded(
            child: DragToMoveArea(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.centerLeft,
                child: const Row(
                  children: [
                    Icon(Icons.sports_esports_rounded, size: 18, color: Color(0xFF27C1A8)),
                    SizedBox(width: 8),
                    Text(
                      'Swargam Launcher',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const _TitleBarButtons(),
        ],
      ),
    );
  }
}

class _TitleBarButtons extends StatelessWidget {
  const _TitleBarButtons();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _TitleButton(
          icon: Icons.minimize_rounded,
          onPressed: () => windowManager.minimize(),
        ),
        _TitleButton(
          icon: Icons.crop_square_rounded,
          onPressed: () async {
            if (await windowManager.isMaximized()) {
              await windowManager.unmaximize();
            } else {
              await windowManager.maximize();
            }
          },
        ),
        _TitleButton(
          icon: Icons.close_rounded,
          hoverColor: Colors.redAccent,
          onPressed: () => windowManager.close(),
        ),
      ],
    );
  }
}

class _TitleButton extends StatefulWidget {
  const _TitleButton({
    required this.icon,
    required this.onPressed,
    this.hoverColor,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final Color? hoverColor;

  @override
  State<_TitleButton> createState() => _TitleButtonState();
}

class _TitleButtonState extends State<_TitleButton> {
  bool _isHovering = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Container(
          width: 46,
          height: 40,
          color: _isHovering
              ? (widget.hoverColor ?? Colors.white.withValues(alpha: 0.08))
              : Colors.transparent,
          child: Icon(
            widget.icon,
            size: 16,
            color: _isHovering ? Colors.white : Colors.white60,
          ),
        ),
      ),
    );
  }
}
