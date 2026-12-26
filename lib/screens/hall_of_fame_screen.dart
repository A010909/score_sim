import 'package:material_ui/material_ui.dart';

import '../database/database_helper.dart';
import '../models/award.dart';
import '../models/council.dart';
import '../theme/app_colors.dart';
import '../widgets/award_plaque_card.dart';
import 'player_profile_screen.dart';
import 'team_detail_screen.dart';

enum _HofCategory {
  all,
  annual,
  champions,
  tournament;

  String get label => switch (this) {
    _HofCategory.all => 'All Honors',
    _HofCategory.annual => 'Annual Ceremony',
    _HofCategory.champions => 'Champions',
    _HofCategory.tournament => 'Tournament',
  };
}

class HallOfFameScreen extends StatefulWidget {
  final Council council;

  const HallOfFameScreen({super.key, required this.council});

  @override
  State<HallOfFameScreen> createState() => _HallOfFameScreenState();
}

class _HallOfFameScreenState extends State<HallOfFameScreen> {
  List<AwardRecord> _allAwards = [];
  bool _isLoading = true;

  // Filters
  int? _selectedYear; // null = All Years
  String _selectedFormat = 'all'; // 'all', 't20', 'odi', 'test'
  _HofCategory _selectedCategory = _HofCategory.all;

  // Ceremony Stage vs Vertical Plaque Wall
  bool _stageMode = true;
  final PageController _stageController = PageController(
    viewportFraction: 0.88,
  );
  final ScrollController _chipScrollController = ScrollController();
  int _activeStageIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadAwards();
  }

  @override
  void dispose() {
    _stageController.dispose();
    _chipScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadAwards() async {
    if (widget.council.id == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }
    try {
      final awards = await DatabaseHelper.instance.getAwardsByCouncil(
        widget.council.id!,
      );
      if (!mounted) return;
      setState(() => _allAwards = awards);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<int> get _availableYears {
    final years = _allAwards.map((a) => a.year).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    return years;
  }

  List<AwardRecord> get _filteredAwards {
    return _allAwards.where((a) {
      if (_selectedYear != null && a.year != _selectedYear) return false;
      if (_selectedFormat != 'all' && a.format != _selectedFormat) return false;
      switch (_selectedCategory) {
        case _HofCategory.annual:
          if (!a.isAnnual) return false;
          break;
        case _HofCategory.champions:
          if (!a.isChampion && a.awardType != 'team_of_year') return false;
          break;
        case _HofCategory.tournament:
          if (a.isAnnual) return false;
          break;
        case _HofCategory.all:
          break;
      }
      return true;
    }).toList();
  }

  void _resetStageToFirst() {
    _activeStageIndex = 0;
    if (_stageController.hasClients) {
      _stageController.jumpToPage(0);
    }
  }

  void _jumpToAward(int idx) {
    final list = _filteredAwards;
    if (idx < 0 || idx >= list.length) return;
    setState(() => _activeStageIndex = idx);
    if (_stageController.hasClients) {
      _stageController.animateToPage(
        idx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _openAwardRecipient(AwardRecord award) async {
    if (award.isTeamAward) {
      final team = await DatabaseHelper.instance.getTeamById(award.recipientId);
      if (!mounted || team == null) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => TeamDetailScreen(team: team)),
      );
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PlayerProfileScreen(
            playerId: award.recipientId,
            initialCouncilId: widget.council.id,
          ),
        ),
      );
    }
    _loadAwards();
  }

  Widget _buildFormatChip(String code, String label) {
    final selected = _selectedFormat == code;
    return GestureDetector(
      onTap: () {
        if (_selectedFormat == code) return;
        setState(() {
          _selectedFormat = code;
          _resetStageToFirst();
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.gold : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.gold : AppColors.goldBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black : AppColors.textPrimary,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildFilterHeader(int filteredCount) {
    final years = _availableYears;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(
          bottom: BorderSide(color: AppColors.gold.withValues(alpha: 0.2)),
        ),
      ),
      child: Column(
        children: [
          // Row 1: Format Pills + Year Dropdown
          Row(
            children: [
              _buildFormatChip('all', 'All'),
              const SizedBox(width: 6),
              _buildFormatChip('t20', 'T20'),
              const SizedBox(width: 6),
              _buildFormatChip('odi', 'ODI'),
              const SizedBox(width: 6),
              _buildFormatChip('test', 'Test'),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int?>(
                    value: _selectedYear,
                    dropdownColor: AppColors.surface,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: AppColors.gold,
                      size: 18,
                    ),
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('All Years'),
                      ),
                      ...years.map(
                        (y) => DropdownMenuItem<int?>(
                          value: y,
                          child: Text('Year $y'),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      if (val == _selectedYear) return;
                      setState(() {
                        _selectedYear = val;
                        _resetStageToFirst();
                      });
                    },
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Row 2: Category Chips + Honor Count
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 28,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _HofCategory.values.length,
                    separatorBuilder: (_, index) => const SizedBox(width: 6),
                    itemBuilder: (context, index) {
                      final cat = _HofCategory.values[index];
                      final selected = _selectedCategory == cat;
                      return GestureDetector(
                        onTap: () {
                          if (_selectedCategory == cat) return;
                          setState(() {
                            _selectedCategory = cat;
                            _resetStageToFirst();
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.gold.withValues(alpha: 0.18)
                                : AppColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected
                                  ? AppColors.gold
                                  : AppColors.goldBorder,
                            ),
                          ),
                          child: Text(
                            cat.label,
                            style: TextStyle(
                              color: selected
                                  ? AppColors.gold
                                  : AppColors.textMuted,
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$filteredCount Honors',
                style: const TextStyle(
                  color: AppColors.champagne,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCeremonyStage(List<AwardRecord> awards) {
    final safeIdx = _activeStageIndex.clamp(0, awards.length - 1);

    return Column(
      children: [
        // Stage Spotlight PageView — Each Plaque Owns the Stage
        Expanded(
          child: PageView.builder(
            controller: _stageController,
            itemCount: awards.length,
            onPageChanged: (idx) {
              setState(() => _activeStageIndex = idx);
              if (_chipScrollController.hasClients) {
                final target = (idx * 130.0 - 40.0).clamp(
                  0.0,
                  _chipScrollController.position.maxScrollExtent,
                );
                _chipScrollController.animateTo(
                  target,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                );
              }
            },
            itemBuilder: (context, index) {
              final award = awards[index];
              final isCurrent = index == safeIdx;
              return AnimatedScale(
                scale: isCurrent ? 1.0 : 0.93,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: AnimatedOpacity(
                  opacity: isCurrent ? 1.0 : 0.65,
                  duration: const Duration(milliseconds: 220),
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 14,
                      ),
                      child: AwardPlaqueCard(
                        award: award,
                        onActionTap: () => _openAwardRecipient(award),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        // Bottom Ceremony Navigator & Quick-Jump Plaque Strip
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border(
                top: BorderSide(color: AppColors.gold.withValues(alpha: 0.25)),
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: safeIdx > 0
                          ? () => _jumpToAward(safeIdx - 1)
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                      color: AppColors.gold,
                      disabledColor: AppColors.textMuted.withValues(alpha: 0.3),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                    Text(
                      'HONOR ${safeIdx + 1} OF ${awards.length}',
                      style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                      ),
                    ),
                    IconButton(
                      onPressed: safeIdx < awards.length - 1
                          ? () => _jumpToAward(safeIdx + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                      color: AppColors.gold,
                      disabledColor: AppColors.textMuted.withValues(alpha: 0.3),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 34,
                  child: ListView.separated(
                    controller: _chipScrollController,
                    scrollDirection: Axis.horizontal,
                    itemCount: awards.length,
                    separatorBuilder: (_, index) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final a = awards[index];
                      final selected = index == safeIdx;
                      final accent = awardAccentForType(a.awardType);
                      return GestureDetector(
                        onTap: () => _jumpToAward(index),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected
                                ? accent
                                : AppColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected ? accent : AppColors.goldBorder,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                awardIconForType(a.awardType),
                                size: 13,
                                color: selected ? Colors.black : accent,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                a.awardTitle,
                                style: TextStyle(
                                  color: selected
                                      ? Colors.black
                                      : AppColors.textPrimary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVerticalPlaqueWall(List<AwardRecord> awards) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      itemCount: awards.length,
      separatorBuilder: (_, index) => const SizedBox(height: 22),
      itemBuilder: (context, index) {
        final award = awards[index];
        return AwardPlaqueCard(
          award: award,
          onActionTap: () => _openAwardRecipient(award),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredAwards;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Hall of Fame',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            Text(
              widget.council.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          if (filtered.isNotEmpty)
            IconButton(
              onPressed: () => setState(() => _stageMode = !_stageMode),
              icon: Icon(
                _stageMode
                    ? Icons.view_agenda_outlined
                    : Icons.view_carousel_outlined,
                color: AppColors.gold,
              ),
              tooltip: _stageMode
                  ? 'Switch to Vertical Plaque Wall'
                  : 'Switch to Ceremony Stage',
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildFilterHeader(filtered.length),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.workspace_premium_outlined,
                                  size: 56,
                                  color: AppColors.gold.withValues(alpha: 0.45),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'No Hall of Fame Honors Yet',
                                  style: TextStyle(
                                    color: AppColors.gold,
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _allAwards.isEmpty
                                      ? 'Finish tournaments or complete a calendar year to permanently freeze Champions, POTTs, and Annual Ceremony awards here.'
                                      : 'No honors match the selected Year, Format, or Category filter.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 13,
                                    height: 1.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : (_stageMode
                            ? _buildCeremonyStage(filtered)
                            : _buildVerticalPlaqueWall(filtered)),
                ),
              ],
            ),
    );
  }
}
