import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/learning_session_controller.dart';
import '../../../theme/theme.dart';
import '../../../utils/cloze_blanks.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/app_layout.dart';
import '../../../widgets/stepper_header.dart';
import 'cowrite_screen.dart';

/// Fase 2 — Cloze Test (`SPEC.md` §5.2, `DESIGN_REFERENCE.md` §3.5). No
/// AI call — blanks and answer choices come straight from the locked
/// story's markers via `utils/cloze_blanks.dart`.
class ClozeTestScreen extends ConsumerStatefulWidget {
  const ClozeTestScreen({
    super.key,
    this.random,
    this.optionsOverride,
  });

  /// Optional [Random] instance for shuffling dropdown options (e.g. seeded
  /// in unit/widget tests for deterministic verification). In production,
  /// defaults to a standard non-constant [Random].
  final Random? random;

  /// Optional explicit options override for testing specific permutations.
  final List<String>? optionsOverride;

  @override
  ConsumerState<ClozeTestScreen> createState() => _ClozeTestScreenState();
}

class _ClozeTestScreenState extends ConsumerState<ClozeTestScreen> {
  /// True while "Selanjutnya" saves the answers, so a second tap cannot
  /// open Co-Write twice.
  bool _advancing = false;

  List<String>? _shuffledOptions;

  List<String> _resolveOptions(List<String> wordIds) {
    if (widget.optionsOverride != null) {
      return widget.optionsOverride!;
    }
    return _shuffledOptions ??= shuffleClozeOptions(wordIds, widget.random);
  }

  @override
  void didUpdateWidget(covariant ClozeTestScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.optionsOverride != oldWidget.optionsOverride ||
        widget.random != oldWidget.random) {
      _shuffledOptions = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(learningFlowControllerProvider);
    final controller = ref.read(learningFlowControllerProvider.notifier);
    final segments = buildClozeSegments(state.storyContent ?? '');
    final blanks = blankTargetWords(segments);
    final allAnswered = blanks.every((w) => state.clozeAnswers[w] != null);
    final grading = state.hasSubmittedCloze ? gradeClozeAnswers(segments, state.clozeAnswers) : null;
    final anyWrong = grading != null && grading.values.any((correct) => !correct);
    final options = _resolveOptions(state.wordIds);

    return Scaffold(
      appBar: AppBar(title: const Text('Isi Kata yang Hilang')),
      body: Column(
        children: [
          const StepperHeader(activeIndex: 1),
          Expanded(
            child: AppScrollPage(
              maxWidth: AppContentWidth.reading,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AppNotice(
                    text: 'Pilih kata yang tepat untuk setiap bagian kosong, lalu tekan Periksa Jawaban.',
                    tone: AppTone.info,
                  ),
                  // Above the story, so a phone shows it without scrolling.
                  if (anyWrong) ...[
                    const SizedBox(height: AppSpacing.sm),
                    const AppNotice(
                      text: 'Ada jawaban yang salah. Jawaban yang benar ditandai hijau.',
                      tone: AppTone.error,
                      icon: Icons.info_outline,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  AppSheet(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: _ClozeStory(
                      segments: segments,
                      answers: state.clozeAnswers,
                      options: options,
                      grading: grading,
                      // Milestone 7 Phase 2 Stage 5: once Submit has been
                      // tapped, answers are locked — `hasSubmittedCloze` is
                      // the single existing source of truth for this (also
                      // what reveals the grading colors and swaps the
                      // button to "Selanjutnya"), so no second submission
                      // flag is introduced here.
                      locked: state.hasSubmittedCloze,
                      onAnswerChanged: controller.setClozeAnswer,
                    ),
                  ),
                  if (state.clozeSubmitError != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    AppNotice(
                      text: state.clozeSubmitError!,
                      tone: AppTone.error,
                    ),
                  ],
                ],
              ),
            ),
          ),
          AppBottomBar(
            maxWidth: AppContentWidth.reading,
            child: state.hasSubmittedCloze
                ? FilledButton(
                    onPressed: _advancing
                        ? null
                        : () async {
                          setState(() => _advancing = true);
                          try {
                            await controller.confirmClozeAndAdvance(segments);
                          } finally {
                            if (mounted) setState(() => _advancing = false);
                          }
                          // `confirmClozeAndAdvance` no longer throws on
                          // failure (Milestone 7 Phase 2 Stage 3) — check
                          // the freshly-updated state to see whether the
                          // write actually succeeded before navigating on;
                          // a failure leaves `clozeSubmitError` set and
                          // `currentPhase` still `clozeTest`, so the
                          // student stays here and can retry.
                          final succeeded =
                              ref.read(learningFlowControllerProvider).clozeSubmitError == null;
                          if (succeeded && context.mounted) {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const CowriteScreen()),
                            );
                          }
                        },
                    child: _advancing
                        ? const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppButtonSpinner(size: 16),
                              SizedBox(width: AppSpacing.sm),
                              Flexible(child: Text('Menyimpan…')),
                            ],
                          )
                        : const Text('Selanjutnya →'),
                  )
                : FilledButton(
                    onPressed: allAnswered ? controller.submitCloze : null,
                    child: const Text('Periksa Jawaban'),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ClozeStory extends StatelessWidget {
  const _ClozeStory({
    required this.segments,
    required this.answers,
    required this.options,
    required this.grading,
    required this.locked,
    required this.onAnswerChanged,
  });

  final List<ClozeSegment> segments;
  final Map<String, String?> answers;
  final List<String> options;
  final Map<String, bool>? grading;

  /// `true` once Submit has been tapped — every dropdown becomes
  /// non-interactive (`onChanged: null`), so an already-graded answer can
  /// never be changed afterward (Milestone 7 Phase 2 Stage 5).
  final bool locked;
  final void Function(String targetWord, String? answer) onAnswerChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Text.rich(
        TextSpan(
          style: AppTextStyles.clozeStory,
          children: [
            for (final segment in segments)
              switch (segment) {
                ClozePlainSegment(:final text) => TextSpan(text: text),
                // Milestone 7 Phase 2 Stage 4: deliberately plain, unstyled
                // text — never highlighted like Fase 1's story view. A
                // repeated target word's surface form must not visually
                // leak the answer to the blank left for its first
                // occurrence. See `ClozeHighlightSegment`'s doc comment
                // (`cloze_blanks.dart`) for why this case should no longer
                // actually be reached in the live app at all.
                ClozeHighlightSegment(:final surfaceForm) => TextSpan(text: surfaceForm),
                ClozeBlankSegment(:final targetWord) => WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: _ClozeDropdown(
                      targetWord: targetWord,
                      value: answers[targetWord],
                      options: options,
                      isCorrect: grading?[targetWord],
                      maxWidth: constraints.maxWidth,
                      onChanged: locked ? null : (value) => onAnswerChanged(targetWord, value),
                    ),
                  ),
              },
          ],
        ),
      ),
    );
  }
}

class _ClozeDropdown extends StatelessWidget {
  const _ClozeDropdown({
    required this.targetWord,
    required this.value,
    required this.options,
    required this.isCorrect,
    required this.maxWidth,
    required this.onChanged,
  });

  final String targetWord;
  final String? value;
  final List<String> options;

  /// `null` before grading is revealed; otherwise whether [value] matches
  /// [targetWord].
  final bool? isCorrect;

  /// Width of the story column. A blank can never be wider than a line, so a
  /// long multi-word option on a narrow phone truncates instead of
  /// overflowing the page.
  final double maxWidth;

  /// `null` once the answer is locked (Milestone 7 Phase 2 Stage 5) —
  /// `DropdownButton` treats a `null` `onChanged` as disabled, which is
  /// the only thing that actually makes it non-interactive.
  final void Function(String?)? onChanged;

  /// Horizontal room the box takes around the option text: padding, border,
  /// margin, dropdown arrow, the dropdown's own padding and the grading icon.
  /// Deliberately generous: truncating a near-fit is harmless, overflowing
  /// the story is not.
  static const double _chromeWidth = 104;

  bool _needsTruncation(BuildContext context) {
    final available = maxWidth - _chromeWidth;
    return options.any((option) {
      final painter = TextPainter(
        text: TextSpan(text: option, style: AppTextStyles.bodyStrong),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final tooWide = painter.width > available;
      painter.dispose();
      return tooWide;
    });
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = switch (isCorrect) {
      true => AppColors.success,
      false => AppColors.error,
      null => AppColors.lineStrong,
    };
    final truncate = _needsTruncation(context);

    final dropdown = DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: value,
        hint: const Text('...'),
        isDense: true,
        isExpanded: truncate,
        style: AppTextStyles.bodyStrong.copyWith(color: AppColors.primary),
        borderRadius: BorderRadius.circular(AppRadius.medium),
        dropdownColor: AppColors.surface,
        items: [
          for (final option in options)
            DropdownMenuItem(
              value: option,
              child: Text(option, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: onChanged,
      ),
    );

    return Container(
      constraints: BoxConstraints(minHeight: 40, maxWidth: maxWidth - 4),
      margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        color: switch (isCorrect) {
          true => AppColors.successBackground,
          false => AppColors.errorBackground,
          null => AppColors.surface,
        },
        border: Border.all(color: borderColor, width: isCorrect == null ? 1 : 2),
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Grading never relies on the border color alone.
          if (isCorrect != null) ...[
            Icon(
              isCorrect! ? Icons.check : Icons.close,
              size: 16,
              color: borderColor,
              semanticLabel: isCorrect! ? 'Benar' : 'Salah',
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          truncate ? Flexible(child: dropdown) : dropdown,
        ],
      ),
    );
  }
}
