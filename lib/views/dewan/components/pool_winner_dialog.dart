import 'package:flutter/material.dart';
import '../../../models/scoring_models.dart';
import '../../../services/gelanggang_sync_service.dart';
import '../../../services/pusaka_seni_api_service.dart';
import '../../../theme/app_theme.dart';

class _ActivePartaiGroup {
  final String partaiLabel;
  final String poolName;
  final String categoryTitle;
  final List<AthleteModel> athletes;

  const _ActivePartaiGroup({
    required this.partaiLabel,
    required this.poolName,
    required this.categoryTitle,
    required this.athletes,
  });

  String get displayTitle {
    final p = partaiLabel.trim();
    final pl = poolName.trim();
    if (p.isNotEmpty && p != '-' && pl.isNotEmpty && pl != '-') {
      return '$p • $pl';
    }
    if (pl.isNotEmpty && pl != '-') return pl;
    if (p.isNotEmpty && p != '-') return p;
    return 'Partai Aktif';
  }
}

class PoolWinnerDialog extends StatefulWidget {
  final String arenaCode;
  final AthleteModel activeAthlete;
  final SeniCategory activeCategory;

  const PoolWinnerDialog({
    super.key,
    required this.arenaCode,
    required this.activeAthlete,
    required this.activeCategory,
  });

  @override
  State<PoolWinnerDialog> createState() => _PoolWinnerDialogState();
}

class _PoolWinnerDialogState extends State<PoolWinnerDialog> {
  bool _isLoading = true;
  _ActivePartaiGroup? _activeGroup;

  @override
  void initState() {
    super.initState();
    _loadPoolRankings();
  }

  bool get _hasActiveMatch =>
      GelanggangSyncService.athleteIdentityKey(widget.activeAthlete).isNotEmpty;

  bool _belongsToActivePartai(AthleteModel candidate) {
    final active = widget.activeAthlete;
    final targetPoolDoc = active.poolDocId?.trim() ?? '';
    final candPoolDoc = candidate.poolDocId?.trim() ?? '';
    if (targetPoolDoc.isNotEmpty && candPoolDoc.isNotEmpty) {
      return candPoolDoc == targetPoolDoc;
    }

    final targetPool = active.pool.trim().toLowerCase();
    final candPool = candidate.pool.trim().toLowerCase();
    final targetPartai = active.partai.trim().toLowerCase();
    final candPartai = candidate.partai.trim().toLowerCase();
    final targetCat = SeniCategory.fromString(active.category);
    final candCat = SeniCategory.fromString(candidate.category);

    if (targetPool.isNotEmpty && targetPool != '-' && candPool == targetPool) {
      return candCat == targetCat;
    }
    if (targetPartai.isNotEmpty &&
        targetPartai != '-' &&
        candPartai == targetPartai) {
      return candCat == targetCat;
    }
    return GelanggangSyncService.isSameAthlete(candidate, active);
  }

  Future<void> _loadPoolRankings() async {
    if (!_hasActiveMatch) {
      if (mounted) {
        setState(() {
          _activeGroup = null;
          _isLoading = false;
        });
      }
      return;
    }

    setState(() => _isLoading = true);
    final sync = GelanggangSyncService.instance;
    final state = sync.getArenaState(widget.arenaCode);
    final api = PusakaSeniApiService();

    List<AthleteModel> pesertas = [];
    try {
      pesertas = await api.fetchPesertas(
        eventId: state.lockedEventId,
        eventDocId: state.lockedEventDocId,
        gelanggangDocId: state.lockedGelanggangDocId,
        rawArenaCode: state.lockedRawArenaCode,
        fallbackToSample: false,
      );
      if (sync.cloudSyncEnabled) {
        final details = await api.fetchFinalizedScoreDetailsByPeserta();
        if (details.isNotEmpty) {
          sync.hydrateFinalizedScoreDetails(
            details,
            arenaCode: widget.arenaCode,
          );
        }
      }
    } catch (_) {}

    // Scope strictly to the currently playing partai / pool only
    final matched = pesertas.where(_belongsToActivePartai).toList();
    if (!matched.any(
      (a) => GelanggangSyncService.isSameAthlete(a, widget.activeAthlete),
    )) {
      matched.add(widget.activeAthlete);
    }

    final first = matched.first;
    final resolvedPartai =
        widget.activeAthlete.partai.trim().isNotEmpty &&
            widget.activeAthlete.partai.trim() != '-'
        ? widget.activeAthlete.partai.trim()
        : first.partai.trim();
    final resolvedPool =
        widget.activeAthlete.pool.trim().isNotEmpty &&
            widget.activeAthlete.pool.trim() != '-'
        ? widget.activeAthlete.pool.trim()
        : (first.pool.trim().isNotEmpty ? first.pool.trim() : 'Pool');

    if (mounted) {
      setState(() {
        _activeGroup = _ActivePartaiGroup(
          partaiLabel: resolvedPartai,
          poolName: resolvedPool,
          categoryTitle: widget.activeCategory.title,
          athletes: matched,
        );
        _isLoading = false;
      });
    }
  }

  List<WinnerEntry> _buildPodiumForGroup(_ActivePartaiGroup group) {
    final sync = GelanggangSyncService.instance;
    final List<
      ({
        AthleteModel athlete,
        double score,
        double? stdDev,
        List<double> juriScores,
        String? performanceTime,
      })
    >
    completed = [];

    for (final a in group.athletes) {
      final sc = sync.getAthleteScore(a, arenaCode: widget.arenaCode);
      if (sc != null) {
        final detail = sync.getAthleteScoreDetail(
          a,
          arenaCode: widget.arenaCode,
        );
        final jScores = detail?.juriScores ?? const <double>[];
        final sd = jScores.length >= 2
            ? FinalizedScoreDetail.computeStdDev(jScores)
            : (detail?.effectiveStdDev ??
                  sync.getAthleteStdDev(a, arenaCode: widget.arenaCode) ??
                  0.0);
        completed.add((
          athlete: a,
          score: sc,
          stdDev: sd,
          juriScores: jScores,
          performanceTime: detail?.performanceTime,
        ));
      }
    }

    final int targetSec = sync
        .getArenaState(widget.arenaCode)
        .targetDurationSeconds;

    int? parseTimeToSeconds(String? raw) {
      if (raw == null || raw.trim().isEmpty) return null;
      final parts = raw.trim().split(RegExp(r'[:.]'));
      if (parts.length != 2) return null;
      final m = int.tryParse(parts[0].trim());
      final s = int.tryParse(parts[1].trim());
      if (m == null || s == null) return null;
      return (m * 60) + s;
    }

    // Standard IPSI / O2SN ranking:
    // 1. Highest Nilai Final (Nilai Median - Total Hukuman) — compared with 1e-6 epsilon
    //    so IEEE-754 float noise never skips the Standard Deviation tie-breaker.
    // 2. Lowest Standard Deviation (=STDEV, divisor N-1) — compared with 1e-9 epsilon.
    // 3. Closest performance time to target duration (e.g. 03:00 / 01:20 / 01:40).
    completed.sort((a, b) {
      final double scoreDiff = b.score - a.score;
      if (scoreDiff.abs() > 1e-6) {
        return scoreDiff > 0 ? 1 : -1;
      }
      final double sdA = a.stdDev ?? double.infinity;
      final double sdB = b.stdDev ?? double.infinity;
      final double sdDiff = sdA - sdB;
      if (sdDiff.abs() > 1e-9) {
        return sdDiff < 0 ? -1 : 1;
      }
      final secA = parseTimeToSeconds(a.performanceTime);
      final secB = parseTimeToSeconds(b.performanceTime);
      if (secA != null && secB != null) {
        return (secA - targetSec).abs().compareTo((secB - targetSec).abs());
      }
      return 0;
    });

    final top = completed.take(4).toList();
    final bool hasSharedThird = top.length >= 4;
    final List<WinnerEntry> winners = [];

    for (int i = 0; i < top.length; i++) {
      final item = top[i];
      final int rankOrder = i + 1;
      String rankLabel;
      if (rankOrder == 1) {
        rankLabel = 'JUARA 1';
      } else if (rankOrder == 2) {
        rankLabel = 'JUARA 2';
      } else {
        rankLabel = hasSharedThird ? 'JUARA 3 BERSAMA' : 'JUARA 3';
      }
      winners.add(
        WinnerEntry(
          rankOrder: rankOrder,
          rankLabel: rankLabel,
          athleteName: item.athlete.name,
          kontingen: item.athlete.kontingen,
          score: item.score,
          stdDev: item.stdDev,
          juriScores: item.juriScores,
          performanceTime: item.performanceTime,
        ),
      );
    }
    return winners;
  }

  @override
  Widget build(BuildContext context) {
    final group = _activeGroup;
    final sync = GelanggangSyncService.instance;
    final winners = group != null
        ? _buildPodiumForGroup(group)
        : <WinnerEntry>[];
    final int totalInPool = group?.athletes.length ?? 0;
    final int completedCount = group == null
        ? 0
        : group.athletes
              .where(
                (a) => sync.isAthleteCompleted(a, arenaCode: widget.arenaCode),
              )
              .length;
    final bool allCompleted = totalInPool > 0 && completedCount >= totalInPool;
    final maxH = MediaQuery.sizeOf(context).height * 0.88;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520, maxHeight: maxH),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: AppDecorations.card(
            radius: 22,
            borderColor: AppColors.border,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Clean Title Row (No excess icons)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Penentuan Pemenang Partai Aktif',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Juara 1, Juara 2, dan Juara 3 Bersama',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _loadPoolRankings,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    child: const Text(
                      'Muat Ulang',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: AppColors.primary,
                      strokeWidth: 2.5,
                    ),
                  ),
                )
              else if (group == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'Belum ada partai yang sedang dimainkan. Silakan pilih partai terlebih dahulu di Panel Dewan.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                )
              else ...[
                // Active Partai / Pool Info Banner (Locked directly to current match — no dropdown)
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: AppDecorations.softTile(
                          radius: 10,
                          color: AppColors.surfaceSoft,
                          borderColor: AppColors.border,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              group.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              group.categoryTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: allCompleted
                            ? AppColors.emeraldSoft
                            : AppColors.amberSoft,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: allCompleted
                              ? AppColors.emeraldBorder
                              : AppColors.amberBorder,
                        ),
                      ),
                      child: Text(
                        '$completedCount/$totalInPool Selesai',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'monospace',
                          color: allCompleted
                              ? AppColors.emeraldText
                              : AppColors.amberText,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (winners.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: AppDecorations.softTile(radius: 14),
                    child: Text(
                      'Belum ada peserta pada ${group.displayTitle} yang nilainya disahkan.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      itemCount: winners.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final w = winners[idx];
                        return _buildWinnerPreviewRow(w);
                      },
                    ),
                  ),

                if (!allCompleted && winners.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Catatan: masih ada ${totalInPool - completedCount} peserta pada partai ini yang belum disahkan.',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppColors.amberText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        side: BorderSide(color: AppColors.borderStrong),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Text(
                        'Tutup',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: (group == null || winners.isEmpty)
                          ? null
                          : () {
                              GelanggangSyncService.instance
                                  .dewanPublishWinners(
                                    poolName: group.displayTitle,
                                    categoryTitle: group.categoryTitle,
                                    winners: winners,
                                    arenaCode: widget.arenaCode,
                                  );
                              Navigator.of(context).pop(true);
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.emerald,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: AppColors.surfaceMuted,
                        disabledForegroundColor: AppColors.textMuted,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Umumkan ke Monitor Audiens',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWinnerPreviewRow(WinnerEntry w) {
    Color badgeBg;
    Color badgeText;
    Color borderColor;
    if (w.rankOrder == 1) {
      badgeBg = const Color(0xFFFEF08A);
      badgeText = const Color(0xFF854D0E);
      borderColor = const Color(0xFFEAB308);
    } else if (w.rankOrder == 2) {
      badgeBg = AppColors.surfaceMuted;
      badgeText = AppColors.textPrimary;
      borderColor = AppColors.borderStrong;
    } else {
      badgeBg = AppColors.amberSoft;
      badgeText = AppColors.amberText;
      borderColor = AppColors.amberBorder;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: borderColor,
          width: w.rankOrder == 1 ? 1.5 : 1.0,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              w.rankLabel,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                color: badgeText,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  w.athleteName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  w.kontingen,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                w.score.toStringAsFixed(3),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  fontFamily: 'monospace',
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                'SD: ${w.effectiveStdDev.toStringAsFixed(9)}',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'monospace',
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
