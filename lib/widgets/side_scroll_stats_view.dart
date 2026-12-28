import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../engine/stats_repository.dart';
import '../theme/app_colors.dart';
import 'player_avatar.dart';

class SideScrollStatsView extends StatefulWidget {
  final List<StatLeaderboard> leaderboards;
  final ValueChanged<StatEntry>? onEntryTap;
  final String emptyMessage;

  const SideScrollStatsView({
    super.key,
    required this.leaderboards,
    this.onEntryTap,
    this.emptyMessage =
        'No finalized stats yet.\nComplete matches to populate leaderboards.',
  });

  @override
  State<SideScrollStatsView> createState() => _SideScrollStatsViewState();
}

class _SideScrollStatsViewState extends State<SideScrollStatsView> {
  late PageController _pageController;
  final ScrollController _tabScrollController = ScrollController();
  int _activeIndex = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: 0);
  }

  @override
  void didUpdateWidget(covariant SideScrollStatsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leaderboards.isEmpty) {
      _activeIndex = 0;
    } else if (_activeIndex >= widget.leaderboards.length) {
      _activeIndex = 0;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _tabScrollController.dispose();
    super.dispose();
  }

  void _jumpToIndex(int index) {
    if (index < 0 || index >= widget.leaderboards.length) return;
    setState(() => _activeIndex = index);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
    _scrollTabIntoView(index);
  }

  void _scrollTabIntoView(int index) {
    if (!_tabScrollController.hasClients) return;
    final targetOffset = (index * 116.0 - 40.0).clamp(
      0.0,
      _tabScrollController.position.maxScrollExtent,
    );
    _tabScrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  void _openCategoryJumpSheet() {
    if (widget.leaderboards.isEmpty) return;

    // Group leaderboard indices by category preserving order
    final List<String> categoryOrder = [];
    final Map<String, List<int>> byCategory = {};
    for (int i = 0; i < widget.leaderboards.length; i++) {
      final cat = widget.leaderboards[i].category;
      if (!byCategory.containsKey(cat)) {
        categoryOrder.add(cat);
        byCategory[cat] = [];
      }
      byCategory[cat]!.add(i);
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          maxChildSize: 0.9,
          minChildSize: 0.45,
          builder: (context, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Jump to Stat',
                        style: TextStyle(
                          color: AppColors.gold,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${widget.leaderboards.length} Categories',
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: categoryOrder.length,
                      itemBuilder: (context, catIdx) {
                        final cat = categoryOrder[catIdx];
                        final indices = byCategory[cat]!;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cat.toUpperCase(),
                                style: const TextStyle(
                                  color: AppColors.gold,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: indices.map((idx) {
                                  final board = widget.leaderboards[idx];
                                  final isCurrent = idx == _activeIndex;
                                  return GestureDetector(
                                    onTap: () {
                                      Navigator.pop(sheetCtx);
                                      _jumpToIndex(idx);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isCurrent
                                            ? AppColors.gold
                                            : AppColors.surfaceElevated,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: isCurrent
                                              ? AppColors.gold
                                              : AppColors.goldBorder,
                                        ),
                                      ),
                                      child: Text(
                                        board.title,
                                        style: TextStyle(
                                          color: isCurrent
                                              ? Colors.black
                                              : AppColors.textPrimary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Color? _podiumColorForRank(int rank) => switch (rank) {
    1 => AppColors.gold,
    2 => AppColors.silver,
    3 => AppColors.bronze,
    _ => null,
  };

  Widget _buildRankBadge(int rank) {
    final medalColor = _podiumColorForRank(rank);
    if (medalColor == null) {
      return SizedBox(
        width: 26,
        child: Text(
          '$rank',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    }

    return SizedBox(
      width: 26,
      height: 26,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.workspace_premium, color: medalColor, size: 26),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              '$rank',
              style: const TextStyle(
                color: Colors.black,
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatar(StatEntry entry, Color borderColor) {
    if (!entry.isTeam) {
      return PlayerAvatar(
        photoPath: entry.imagePath,
        jerseyNumber: entry.jerseyNumber,
        size: 34,
      );
    }

    final hasFile =
        entry.imagePath != null && File(entry.imagePath!).existsSync();
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        shape: BoxShape.circle,
        border: hasFile ? null : Border.all(color: borderColor, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: hasFile
          ? Image.file(
              File(entry.imagePath!),
              fit: BoxFit.cover,
              width: 34,
              height: 34,
            )
          : Text(
              entry.shortName,
              style: const TextStyle(
                color: AppColors.gold,
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
              ),
            ),
    );
  }

  Widget _buildStatRow(int rank, StatEntry entry) {
    final medalColor = _podiumColorForRank(rank);
    final isPodium = medalColor != null;

    final rowContent = Row(
      children: [
        _buildRankBadge(rank),
        const SizedBox(width: 8),
        _buildAvatar(entry, medalColor ?? AppColors.goldBorder),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: isPodium ? FontWeight.bold : FontWeight.w600,
                ),
              ),
              if (entry.subtitle.isNotEmpty)
                Text(
                  entry.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                  ),
                ),
            ],
          ),
        ),
        _StatValCell(
          entry.col1,
          width: 48,
          isBold: true,
          color: medalColor ?? AppColors.gold,
        ),
        _StatValCell(entry.col2, width: 42),
        _StatValCell(entry.col3, width: 46),
      ],
    );

    final onTap = widget.onEntryTap == null
        ? null
        : () => widget.onEntryTap!(entry);

    if (isPodium) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    medalColor.withValues(alpha: 0.16),
                    AppColors.surfaceElevated,
                  ],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: medalColor.withValues(alpha: 0.7),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: medalColor.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: rowContent,
            ),
          ),
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: AppColors.gold.withValues(alpha: 0.08),
              width: 0.8,
            ),
          ),
        ),
        child: rowContent,
      ),
    );
  }

  Widget _buildBoardPage(StatLeaderboard board) {
    if (board.entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                board.title,
                style: const TextStyle(
                  color: AppColors.gold,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.emptyMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
              if (board.cutoffNote != null) ...[
                const SizedBox(height: 8),
                Text(
                  board.cutoffNote!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.champagne,
                    fontSize: 11,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 24),
      children: [
        Container(
          padding: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.goldBorder),
          ),
          child: Column(
            children: [
              // Board Title & Cutoff Note Header
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      board.title.toUpperCase(),
                      style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.7,
                      ),
                    ),
                    Text(
                      'Top ${board.entries.length}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (board.cutoffNote != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      board.cutoffNote!,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                ),

              // Column Headers
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 26,
                      child: Text(
                        '#',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const Expanded(child: SizedBox()),
                    _StatHeaderCell(board.col1Label, width: 48),
                    _StatHeaderCell(board.col2Label, width: 42),
                    _StatHeaderCell(board.col3Label, width: 46),
                  ],
                ),
              ),
              Divider(color: AppColors.gold.withValues(alpha: 0.2), height: 1),
              const SizedBox(height: 4),

              // Top-3 Gold/Silver/Bronze Podium + Ranks 4–100
              ...board.entries.asMap().entries.map((e) {
                return _buildStatRow(e.key + 1, e.value);
              }),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.leaderboards.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            widget.emptyMessage,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 14,
              height: 1.5,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        // Side-Scrollable Stat Tabs + 1-Tap Category Jump Button
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
          child: Row(
            children: [
              GestureDetector(
                onTap: _openCategoryJumpSheet,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.gold),
                  ),
                  child: const Icon(
                    Icons.menu_rounded,
                    color: AppColors.gold,
                    size: 19,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: ListView.separated(
                    controller: _tabScrollController,
                    scrollDirection: Axis.horizontal,
                    itemCount: widget.leaderboards.length,
                    separatorBuilder: (_, index) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final board = widget.leaderboards[index];
                      final isSelected = index == _activeIndex;
                      return GestureDetector(
                        onTap: () => _jumpToIndex(index),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.gold
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.gold
                                  : AppColors.goldBorder,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            board.title,
                            style: TextStyle(
                              color: isSelected
                                  ? Colors.black
                                  : AppColors.textPrimary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),

        // Swipeable Leaderboard Pages
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            itemCount: widget.leaderboards.length,
            onPageChanged: (idx) {
              setState(() => _activeIndex = idx);
              _scrollTabIntoView(idx);
            },
            itemBuilder: (context, index) {
              return _buildBoardPage(widget.leaderboards[index]);
            },
          ),
        ),
      ],
    );
  }
}

class _StatHeaderCell extends StatelessWidget {
  final String text;
  final double width;

  const _StatHeaderCell(this.text, {required this.width});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _StatValCell extends StatelessWidget {
  final String text;
  final double width;
  final bool isBold;
  final Color? color;

  const _StatValCell(
    this.text, {
    required this.width,
    this.isBold = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color ?? AppColors.textPrimary,
          fontSize: 12,
          fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
        ),
      ),
    );
  }
}
