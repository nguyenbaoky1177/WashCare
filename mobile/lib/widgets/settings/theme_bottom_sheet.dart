import 'package:flutter/material.dart';

import '../../core/app_settings.dart';

class ThemeBottomSheet extends StatelessWidget {
  const ThemeBottomSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (_) => const ThemeBottomSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    return SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => SwitchListTile(
          title: const Text('Chế độ tối'),
          value: settings.dark,
          onChanged: settings.setDark,
        ),
      ),
    );
  }
}
