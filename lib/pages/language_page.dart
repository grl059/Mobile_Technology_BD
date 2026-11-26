import 'package:flutter/material.dart';

import '../core/core.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';

/// Аппын хэл сонгох (Монгол, English).
class LanguagePage extends StatelessWidget {
  const LanguagePage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final s = context.s;
    final p = context.pal;

    return Scaffold(
      backgroundColor: p.page,
      body: ScreenPage(
        children: [
          DetailHeader(title: s('lang.title'), eyebrow: s('lang.eyebrow')),
          Center(
            child: _LanguageBadge(
              selected: app.language,
              onSelect: app.setLanguage,
            ),
          ),
          const SizedBox(height: 22),
          SettingsCard(
            children: [
              for (final code in AppState.supportedLanguages)
                ChoiceTile(
                  key: Key('lang_$code'),
                  title: S.nativeName(code),
                  subtitle: s('lang.$code'),
                  selected: app.language == code,
                  onTap: () => app.setLanguage(code),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            s('lang.note'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: p.muted),
          ),
        ],
      ),
    );
  }
}

/// Дээд хэсгийн "MN / EN" тэмдэг. Идэвхтэй хэлний код тодорч харагдана,
/// дарж шууд солино.
class _LanguageBadge extends StatelessWidget {
  const _LanguageBadge({required this.selected, required this.onSelect});

  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final codes = AppState.supportedLanguages;
    return Container(
      key: const Key('lang_badge'),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: p.highlight,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < codes.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '/',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: p.muted,
                  ),
                ),
              ),
            _CodeChip(
              code: codes[i],
              active: selected == codes[i],
              onTap: () => onSelect(codes[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _CodeChip extends StatelessWidget {
  const _CodeChip({required this.code, required this.active, required this.onTap});

  final String code;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      button: true,
      selected: active,
      label: S.nativeName(code),
      child: GestureDetector(
        key: Key('lang_badge_$code'),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 72,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? p.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            code.toUpperCase(),
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: active ? Colors.white : p.muted,
            ),
          ),
        ),
      ),
    );
  }
}
