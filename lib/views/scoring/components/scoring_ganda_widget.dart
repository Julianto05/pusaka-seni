import 'package:flutter/material.dart';
import '../../../models/scoring_models.dart';
import '../../../theme/app_theme.dart';
import 'modals/confirm_ganda_dialog.dart';
import 'modals/reset_confirm_dialog.dart';

class ScoringGandaWidget extends StatefulWidget {
  final AthleteModel athlete;
  final int juriNumber;
  final SeniCategory category;
  final double? attackDefense;
  final double? firmnessHarmony;
  final double? soulfulness;
  final bool isJuriReady;
  final VoidCallback? onRequireReady;

  // Callbacks
  final ValueChanged<double> onSelectAttackDefense;
  final ValueChanged<double> onSelectFirmnessHarmony;
  final ValueChanged<double> onSelectSoulfulness;
  final VoidCallback onResetAction;
  final VoidCallback onSubmitScores;

  const ScoringGandaWidget({
    super.key,
    required this.athlete,
    required this.juriNumber,
    required this.category,
    required this.attackDefense,
    required this.firmnessHarmony,
    required this.soulfulness,
    this.isJuriReady = true,
    this.onRequireReady,
    required this.onSelectAttackDefense,
    required this.onSelectFirmnessHarmony,
    required this.onSelectSoulfulness,
    required this.onResetAction,
    required this.onSubmitScores,
  });

  static const double baseScore = 9.10;
  static const double maxTotalScore = 10.00;

  static final List<double> values30 = List.generate(
    30,
    (index) => double.parse(((index + 1) * 0.01).toStringAsFixed(2)),
  );

  @override
  State<ScoringGandaWidget> createState() => _ScoringGandaWidgetState();
}

class _ScoringGandaWidgetState extends State<ScoringGandaWidget> {
  int _activeAspectTab = 0; // For compact view (0: AD, 1: FH, 2: SF)

  @override
  Widget build(BuildContext context) {
    final double totalAddition =
        (widget.attackDefense ?? 0.0) +
        (widget.firmnessHarmony ?? 0.0) +
        (widget.soulfulness ?? 0.0);
    final double totalScore = (ScoringGandaWidget.baseScore + totalAddition)
        .clamp(ScoringGandaWidget.baseScore, ScoringGandaWidget.maxTotalScore);
    final bool allFilled =
        widget.attackDefense != null &&
        widget.firmnessHarmony != null &&
        widget.soulfulness != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;

        return Column(
          children: [
            // Lock Banner if Juri Not Ready
            if (!widget.isJuriReady)
              Container(
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primaryBorder),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.lock_rounded,
                      color: AppColors.primary,
                      size: 14,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'PENILAIAN DIKUNCI: Konfirmasi READY terlebih dahulu untuk mulai menilai',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: widget.onRequireReady,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.emerald,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Text(
                          'KLIK READY',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // If compact screen, show a neat Tab Switcher for the 3 aspects
            if (!isWide) ...[_buildAspectTabBar(), const SizedBox(height: 6)],

            // Main aspect display
            Expanded(
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _buildAttackDefenseCard()),
                        const SizedBox(width: 8),
                        Expanded(child: _buildFirmnessHarmonyCard()),
                        const SizedBox(width: 8),
                        Expanded(child: _buildSoulfulnessCard()),
                      ],
                    )
                  : _buildActiveCompactCard(),
            ),
            const SizedBox(height: 7),

            // Bottom bar
            _buildBottomBar(context, totalScore, allFilled),
          ],
        );
      },
    );
  }

  Widget _buildAspectTabBar() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: AppDecorations.card(
        radius: 14,
        borderColor: AppColors.border,
        elevated: false,
      ),
      child: Row(
        children: [
          _buildTabItem(
            index: 0,
            label: '1. Serang Bela',
            value: widget.attackDefense,
            color: AppColors.emerald,
          ),
          const SizedBox(width: 4),
          _buildTabItem(
            index: 1,
            label: '2. Kemantapan',
            value: widget.firmnessHarmony,
            color: AppColors.sky,
          ),
          const SizedBox(width: 4),
          _buildTabItem(
            index: 2,
            label: '3. Penjiwaan',
            value: widget.soulfulness,
            color: AppColors.amber,
          ),
        ],
      ),
    );
  }

  Widget _buildTabItem({
    required int index,
    required String label,
    required double? value,
    required Color color,
  }) {
    final isSelected = _activeAspectTab == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _activeAspectTab = index),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? color : Colors.transparent,
              width: 1.2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value != null ? '+${value.toStringAsFixed(2)}' : 'Belum',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  color: value != null ? color : AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveCompactCard() {
    switch (_activeAspectTab) {
      case 0:
        return _buildAttackDefenseCard();
      case 1:
        return _buildFirmnessHarmonyCard();
      case 2:
      default:
        return _buildSoulfulnessCard();
    }
  }

  Widget _buildAttackDefenseCard() {
    return _buildAspectCard(
      stepNumber: '1',
      title: 'Teknik Serang Bela',
      subtitle: 'Penambahan Nilai (0.01 - 0.30)',
      value: widget.attackDefense,
      themeColor: AppColors.emerald,
      onSelect: widget.onSelectAttackDefense,
    );
  }

  Widget _buildFirmnessHarmonyCard() {
    return _buildAspectCard(
      stepNumber: '2',
      title: 'Kemantapan & Keselarasan',
      subtitle: 'Penambahan Nilai (0.01 - 0.30)',
      value: widget.firmnessHarmony,
      themeColor: AppColors.sky,
      onSelect: widget.onSelectFirmnessHarmony,
    );
  }

  Widget _buildSoulfulnessCard() {
    return _buildAspectCard(
      stepNumber: '3',
      title: 'Penjiwaan & Karakter',
      subtitle: 'Penambahan Nilai (0.01 - 0.30)',
      value: widget.soulfulness,
      themeColor: AppColors.amber,
      onSelect: widget.onSelectSoulfulness,
    );
  }

  Widget _buildAspectCard({
    required String stepNumber,
    required String title,
    required String subtitle,
    required double? value,
    required Color themeColor,
    required ValueChanged<double> onSelect,
  }) {
    void onChanged(double v) {
      if (!widget.isJuriReady) {
        widget.onRequireReady?.call();
        return;
      }
      onSelect(v);
    }

    void onStepChange(double delta) {
      if (!widget.isJuriReady) {
        widget.onRequireReady?.call();
        return;
      }
      final base = value ?? (delta > 0 ? 0.00 : 0.01);
      final next = (base + delta).clamp(0.01, 0.30);
      onSelect(double.parse(next.toStringAsFixed(2)));
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: AppDecorations.card(
        radius: 18,
        borderColor: value != null
            ? themeColor.withValues(alpha: 0.45)
            : AppColors.border,
        borderWidth: value != null ? 1.4 : 1.0,
      ),
      child: Column(
        children: [
          // Card Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: themeColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: themeColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          stepNumber,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: themeColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 8.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              // Current Value Display
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: value != null
                      ? themeColor.withValues(alpha: 0.14)
                      : AppColors.surfaceSoft,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: value != null
                        ? themeColor.withValues(alpha: 0.45)
                        : AppColors.border,
                  ),
                ),
                child: Text(
                  value != null ? '+${value.toStringAsFixed(2)}' : 'Belum',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'monospace',
                    color: value != null ? themeColor : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // 30 Buttons Grid (5 cols x 6 rows: +0.01 s/d +0.30)
          Expanded(
            child: GridView.builder(
              physics: const BouncingScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                mainAxisSpacing: 5,
                crossAxisSpacing: 5,
                childAspectRatio: 1.75,
              ),
              itemCount: ScoringGandaWidget.values30.length,
              itemBuilder: (context, index) {
                final v = ScoringGandaWidget.values30[index];
                final isSelected = value == v;

                return InkWell(
                  onTap: () => onChanged(v),
                  borderRadius: BorderRadius.circular(7),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isSelected ? themeColor : AppColors.surfaceSoft,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: isSelected ? themeColor : AppColors.border,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: themeColor.withValues(alpha: 0.3),
                                blurRadius: 5,
                              ),
                            ]
                          : null,
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '+${v.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: isSelected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            fontFamily: 'monospace',
                            color: isSelected
                                ? Colors.white
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 5),

          // Quick Steppers
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => onStepChange(-0.01),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8.5),
                    decoration: AppDecorations.softTile(
                      radius: 9,
                      color: AppColors.surfaceSoft,
                      borderColor: AppColors.border,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.remove,
                          size: 15,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '0.01',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: InkWell(
                  onTap: () => onStepChange(0.01),
                  borderRadius: BorderRadius.circular(9),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8.5),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldSoft,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: AppColors.emeraldBorder),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.add,
                          size: 15,
                          color: AppColors.emerald,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '0.01',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.emeraldText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(
    BuildContext context,
    double totalScore,
    bool allFilled,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: AppDecorations.card(
        radius: 15,
        borderColor: AppColors.border,
        elevated: false,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  Text(
                    'NILAI: ',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textMuted,
                    ),
                  ),
                  Text(
                    ScoringGandaWidget.baseScore.toStringAsFixed(2),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Text(
                    ' + ',
                    style: TextStyle(
                      color: AppColors.emerald,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    widget.attackDefense != null
                        ? widget.attackDefense!.toStringAsFixed(2)
                        : '0.00',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                      color: (widget.attackDefense ?? 0.0) > 0
                          ? AppColors.emeraldText
                          : AppColors.textMuted,
                    ),
                  ),
                  const Text(
                    ' + ',
                    style: TextStyle(
                      color: AppColors.emerald,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    widget.firmnessHarmony != null
                        ? widget.firmnessHarmony!.toStringAsFixed(2)
                        : '0.00',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                      color: (widget.firmnessHarmony ?? 0.0) > 0
                          ? AppColors.skyText
                          : AppColors.textMuted,
                    ),
                  ),
                  const Text(
                    ' + ',
                    style: TextStyle(
                      color: AppColors.emerald,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    widget.soulfulness != null
                        ? widget.soulfulness!.toStringAsFixed(2)
                        : '0.00',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                      color: (widget.soulfulness ?? 0.0) > 0
                          ? AppColors.amberText
                          : AppColors.textMuted,
                    ),
                  ),
                  Text(
                    ' = ',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    totalScore.toStringAsFixed(2),
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'monospace',
                      color: AppColors.skyText,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton(
                onPressed: () {
                  if (!widget.isJuriReady) {
                    widget.onRequireReady?.call();
                    return;
                  }
                  showDialog(
                    context: context,
                    builder: (_) => ResetConfirmDialog(
                      categoryTitle: widget.category.title,
                      juriNumber: widget.juriNumber,
                      isBaku: false,
                      onReset: widget.onResetAction,
                    ),
                  );
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                  side: BorderSide(color: AppColors.borderStrong),
                  backgroundColor: AppColors.surfaceSoft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  minimumSize: const Size(66, 38),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'Reset',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () {
                  if (!widget.isJuriReady) {
                    widget.onRequireReady?.call();
                    return;
                  }
                  if (!allFilled) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Lengkapi seluruh 3 aspek penilaian (Serang Bela, Kemantapan, Penjiwaan).',
                        ),
                        backgroundColor: AppColors.primary,
                      ),
                    );
                    return;
                  }

                  showDialog(
                    context: context,
                    builder: (_) => ConfirmGandaDialog(
                      juriNumber: widget.juriNumber,
                      categoryTitle: widget.category.title,
                      athleteName: widget.athlete.name,
                      attackDefense: widget.attackDefense ?? 0.0,
                      firmnessHarmony: widget.firmnessHarmony ?? 0.0,
                      soulfulness: widget.soulfulness ?? 0.0,
                      onConfirm: widget.onSubmitScores,
                    ),
                  );
                },
                icon: const Icon(Icons.send_rounded, size: 15),
                label: const Text(
                  'Kirim Nilai',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.borderStrong,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  minimumSize: const Size(102, 38),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
