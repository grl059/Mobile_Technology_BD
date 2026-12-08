import 'dart:async';

import 'package:flutter/material.dart';

import '../core/core.dart';
import 'cards.dart';
import 'layout.dart';

/// Нүүр хуудсанд: [date]-ийн бүртгэлд AI-ийн өгсөн богино, дулаан санал.
/// Ачаалж байх, алдаатай (дахин оролдох), санал байхгүй гэсэн төлөвтэй.
class AiFeedbackCard extends StatelessWidget {
  const AiFeedbackCard({required this.date, super.key});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final p = context.pal;
    final s = context.s;
    final text = app.aiFeedbackFor(date);
    final loading = app.aiFeedbackLoading(date);
    final error = app.aiFeedbackError(date);

    final Widget body;
    if (loading) {
      body = Text(
        s('ai.loading'),
        style: TextStyle(fontSize: 13, height: 1.5, color: p.muted),
      );
    } else if (text != null) {
      body = Text(text, style: const TextStyle(fontSize: 13.5, height: 1.55));
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (error != null)
            Text(
              s(error),
              style: TextStyle(fontSize: 12.5, height: 1.5, color: p.muted),
            ),
          TextButton(
            key: const Key('ai_retry'),
            onPressed: () => unawaited(app.requestMoodFeedback(date)),
            child: Text(
              error != null ? s('ai.retry') : s('ai.generate'),
              style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      );
    }

    return SoftCard(
      key: const Key('home_ai_feedback'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBox(icon: AppIcons.sparkle, color: p.accent),
              const SizedBox(width: 12),
              Expanded(child: Eyebrow(s('ai.eyebrow'))),
            ],
          ),
          const SizedBox(height: 8),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topLeft,
            child: SizedBox(width: double.infinity, child: body),
          ),
        ],
      ),
    );
  }
}
