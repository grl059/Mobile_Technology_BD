import 'package:flutter/material.dart';

import '../core/core.dart';
import '../models/models.dart';
import '../state/breathing.dart';
import '../widgets/widgets.dart';
import 'breathing_page.dart';

/// Сөрөг мэдрэмж (гунигтай, ууртай) мөн эсэх.
bool isHardMood(MoodType? mood) =>
    mood == MoodType.sad || mood == MoodType.angry;

/// Мэдрэмжид тохирох амьсгалын арга:
/// ууртай үед гаргалт урт (4-6), гунигтай үед тэнцүү дөрвөлжин (4-4-4-4).
BreathTechnique tipTechniqueFor(MoodType mood) =>
    mood == MoodType.angry ? relaxBreathing : boxBreathing;

/// Амьсгалын алхмуудыг үгээр тайлбарласан жагсаалт.
List<String> tipSteps(S s, BreathTechnique tech) => [
      for (final step in tech.steps)
        s.f('tip.step.${step.phase.name}', {'n': '${step.seconds}'}),
    ];

/// Сөрөг мэдрэмж тэмдэглэсний дараа гарах текстэн зөвлөмж.
Future<void> showBreathingTip(BuildContext context, MoodType mood) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BreathingTipSheet(mood: mood),
  );
}

class BreathingTipSheet extends StatelessWidget {
  const BreathingTipSheet({required this.mood, super.key});

  final MoodType mood;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = context.s;
    final tech = tipTechniqueFor(mood);
    final steps = tipSteps(s, tech);

    return Container(
      key: const Key('breathing_tip_sheet'),
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 18),
      decoration: BoxDecoration(
        color: p.page,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: p.line,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  IconBox(icon: AppIcons.wind, color: p.accent, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Eyebrow(s('tip.eyebrow')),
                        Text(
                          s('tip.title'),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                s('tip.intro.${mood.name}'),
                style: TextStyle(fontSize: 14, height: 1.55, color: p.muted),
              ),
              const SizedBox(height: 16),
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s(tech.titleKey),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: p.soft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            tech.pattern,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: p.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < steps.length; i++)
                      _StepRow(number: i + 1, text: steps[i]),
                    const SizedBox(height: 4),
                    Text(
                      s('tip.repeat'),
                      style: TextStyle(fontSize: 13, height: 1.5, color: p.ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                s('breath.note'),
                style: TextStyle(fontSize: 12, height: 1.5, color: p.muted),
              ),
              const SizedBox(height: 18),
              PrimaryButton(
                key: const Key('tip_start'),
                icon: AppIcons.playFill,
                label: s('tip.start'),
                onTap: () {
                  final navigator = Navigator.of(context);
                  navigator.pop();
                  navigator.push(BreathingPage.route(initial: tech));
                },
              ),
              const SizedBox(height: 4),
              Center(
                child: TextButton(
                  key: const Key('tip_later'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    s('tip.later'),
                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.mint, shape: BoxShape.circle),
            child: Text(
              '$number',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: p.mintInk,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(text, style: const TextStyle(fontSize: 13.5, height: 1.45)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Нүүр хуудсанд: өнөөдрийн мэдрэмж хүнд байвал богино зөвлөмж харуулна.
class BreathingTipCard extends StatelessWidget {
  const BreathingTipCard({required this.mood, super.key});

  final MoodType mood;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = context.s;
    final tech = tipTechniqueFor(mood);

    return SoftCard(
      key: const Key('home_breathing_tip'),
      onTap: () => showBreathingTip(context, mood),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBox(icon: AppIcons.wind, color: p.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow(s('tip.eyebrow')),
                    Text(
                      s('tip.cardTitle'),
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            tipSteps(s, tech).join(' '),
            style: TextStyle(fontSize: 13, height: 1.5, color: p.muted),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              TextButton(
                onPressed: () => showBreathingTip(context, mood),
                child: Text(
                  s('tip.read'),
                  style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () =>
                    Navigator.of(context).push(BreathingPage.route(initial: tech)),
                icon: Icon(AppIcons.playFill, size: 16, color: p.accent),
                label: Text(
                  s('tip.start'),
                  style: TextStyle(color: p.accent, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
