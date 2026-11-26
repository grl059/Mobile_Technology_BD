/// Амьсгалын үе шат.
enum BreathPhase { inhale, hold, exhale, holdOut }

/// Нэг үе шат: төрөл + үргэлжлэх секунд.
class BreathStep {
  const BreathStep(this.phase, this.seconds);

  final BreathPhase phase;
  final int seconds;
}

/// Сөрөг мэдрэмжийн зөвлөмжид ашиглах амьсгалын арга (үе шатуудын дараалал).
class BreathTechnique {
  const BreathTechnique({
    required this.id,
    required this.pattern,
    required this.steps,
  });

  /// l10n түлхүүр: `breath.<id>`.
  final String id;

  /// Хүнд ойлгомжтой тэмдэглэгээ, жишээ нь "4-6".
  final String pattern;
  final List<BreathStep> steps;

  String get titleKey => 'breath.$id';
}

/// Урт гаргалт: ууртай үед.
const BreathTechnique relaxBreathing = BreathTechnique(
  id: 'relax',
  pattern: '4-6',
  steps: [
    BreathStep(BreathPhase.inhale, 4),
    BreathStep(BreathPhase.exhale, 6),
  ],
);

/// Дөрвөлжин амьсгал: гунигтай үед.
const BreathTechnique boxBreathing = BreathTechnique(
  id: 'box',
  pattern: '4-4-4-4',
  steps: [
    BreathStep(BreathPhase.inhale, 4),
    BreathStep(BreathPhase.hold, 4),
    BreathStep(BreathPhase.exhale, 4),
    BreathStep(BreathPhase.holdOut, 4),
  ],
);
