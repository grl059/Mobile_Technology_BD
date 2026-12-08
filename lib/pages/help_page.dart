import 'package:flutter/material.dart';

import '../core/core.dart';
import '../widgets/widgets.dart';

/// Тусламж: түгээмэл асуулт, хариулт.
class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final p = context.pal;

    return Scaffold(
      backgroundColor: p.page,
      body: ScreenPage(
        children: [
          DetailHeader(title: s('help.title'), eyebrow: s('help.eyebrow')),
          SoftCard(
            color: p.highlight,
            child: Column(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: p.accent,
                  child: const Icon(AppIcons.questionMark,
                      size: 22, color: Colors.white),
                ),
                const SizedBox(height: 10),
                Text(
                  s('help.banner'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  s('help.bannerBody'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: p.muted, height: 1.5),
                ),
              ],
            ),
          ),
          GroupLabel(s('help.faq')),
          SettingsCard(
            children: [
              for (final n in const [1, 2, 3, 4, 5])
                FaqTile(question: s('faq.$n.q'), answer: s('faq.$n.a')),
            ],
          ),
        ],
      ),
    );
  }
}
