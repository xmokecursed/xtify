import 'package:flutter/material.dart';
import '../screens/settings_screen.dart';
import '../theme/app_theme.dart';
import 'glass.dart';

class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context) {
    void open() => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
        );
    if (context.glass) {
      return GlassIconButton(
        icon: Icons.settings_outlined,
        tooltip: 'Settings',
        onPressed: open,
      );
    }
    return IconButton(
      tooltip: 'Settings',
      icon: const Icon(Icons.settings_outlined, color: AppColors.textSecondary),
      onPressed: open,
    );
  }
}
