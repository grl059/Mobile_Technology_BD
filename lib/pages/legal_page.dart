import 'package:flutter/material.dart';

import '../core/core.dart';
import '../widgets/widgets.dart';

enum LegalKind { terms, privacy }

/// Хэсэг бүрийн тоо. Текстүүд нь `legal.<kind>.<n>.t` (гарчиг) ба
/// `legal.<kind>.<n>` (агуулга) түлхүүрээр l10n_strings.dart-д байна.
const Map<LegalKind, int> _sectionCount = {
  LegalKind.terms: 7,
  LegalKind.privacy: 7,
};

/// Үйлчилгээний нөхцөл / Нууцлалын бодлого.
class LegalPage extends StatelessWidget {
  const LegalPage({required this.kind, super.key});

  final LegalKind kind;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final p = context.pal;
    final count = _sectionCount[kind]!;

    return Scaffold(
      backgroundColor: p.page,
      body: ScreenPage(
        children: [
          DetailHeader(
            title: s('legal.${kind.name}'),
            eyebrow: s('legal.eyebrow'),
          ),
          SoftCard(
            color: p.highlight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s('legal.${kind.name}.intro'),
                  style: TextStyle(fontSize: 13.5, height: 1.6, color: p.ink),
                ),
                const SizedBox(height: 8),
                Text(
                  s('legal.updated'),
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (var n = 1; n <= count; n++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _LegalSection(
                number: n,
                title: s('legal.${kind.name}.$n.t'),
                body: s('legal.${kind.name}.$n'),
              ),
            ),
        ],
      ),
    );
  }
}

class _LegalSection extends StatelessWidget {
  const _LegalSection({
    required this.number,
    required this.title,
    required this.body,
  });

  final int number;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.mint, shape: BoxShape.circle),
                child: Text(
                  '$number',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: p.mintInk,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            body,
            style: TextStyle(fontSize: 13.5, height: 1.65, color: p.ink),
          ),
        ],
      ),
    );
  }
}
