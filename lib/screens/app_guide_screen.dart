import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

class AppGuideScreen extends StatefulWidget {
  const AppGuideScreen({super.key});

  @override
  State<AppGuideScreen> createState() => _AppGuideScreenState();
}

class _AppGuideScreenState extends State<AppGuideScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.goldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.gold),
                ),
                child: Icon(icon, color: AppColors.gold, size: 17),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: const TextStyle(
                    color: AppColors.gold,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(color: AppColors.gold.withValues(alpha: 0.18), height: 1),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _buildRuleBullet(String heading, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 6, right: 10),
            decoration: const BoxDecoration(
              color: AppColors.gold,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.45,
                ),
                children: [
                  TextSpan(
                    text: '$heading: ',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  TextSpan(text: body),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormulaBox(String label, String formula, {String? note}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              color: AppColors.gold,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            formula,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              height: 1.35,
            ),
          ),
          if (note != null) ...[
            const SizedBox(height: 4),
            Text(
              note,
              style: const TextStyle(
                color: AppColors.champagne,
                fontSize: 11,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildKeyValTable(List<List<String>> rows) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.goldBorder),
      ),
      child: Column(
        children: rows.asMap().entries.map((entry) {
          final isLast = entry.key == rows.length - 1;
          final row = entry.value;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              border: isLast
                  ? null
                  : Border(
                      bottom: BorderSide(
                        color: AppColors.gold.withValues(alpha: 0.14),
                      ),
                    ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    row[0],
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  row[1],
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: AppColors.gold,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  // ===========================================================================
  // TAB 1: UNIVERSE & HIERARCHY
  // ===========================================================================
  Widget _buildUniverseTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      children: [
        _buildSectionCard(
          title: 'How Score Sim Works',
          icon: Icons.public_outlined,
          children: [
            _buildRuleBullet(
              '100% Offline Cricket Universe',
              'Everything runs locally on your phone with SQLite—no internet, no accounts, and zero external servers. Build multiple governing boards (Councils), franchises, national teams, and multi-year histories.',
            ),
            _buildRuleBullet(
              'Councils',
              'Top-level cricket boards (e.g., ICC, BCCI, Domestic League). Each Council owns its own Teams, Tournaments, Rankings, Records Wall, and Hall of Fame.',
            ),
            _buildRuleBullet(
              'Competitions vs. Seasons',
              'Creating a tournament with an existing name (e.g., "APL") automatically links it to that permanent Competition brand and increments its Season Number (Season 1, Season 2, ...).',
            ),
          ],
        ),
        _buildSectionCard(
          title: 'Global Player Identity (#ID)',
          icon: Icons.badge_outlined,
          children: [
            _buildRuleBullet(
              'One Player, Multiple Teams',
              'Every player gets a unique Global Player ID (#1, #2, ...). You can link the exact same player into multiple teams across different councils using "Add by ID" so their Global Career Profile tracks everything in one place.',
            ),
            _buildRuleBullet(
              'Team-Scoped Roles',
              'Captain (C), Vice-Captain (VC), and Wicket-Keeper (WK) badges are scoped per team and can be overridden on match day.',
            ),
            _buildRuleBullet(
              'Safe Removal vs. Permanent Delete',
              'Removing a player from a team only unlinks them from that squad—their Global ID and career stats stay intact. "Delete Player Permanently" inside Edit Player wipes them across the entire app.',
            ),
          ],
        ),
        _buildSectionCard(
          title: 'Calendar Year & Read-Only Archive',
          icon: Icons.calendar_today_outlined,
          children: [
            _buildRuleBullet(
              'Global App Year',
              'All councils share one master calendar year starting at 2025. Every new tournament and match is permanently stamped with the active year.',
            ),
            _buildRuleBullet(
              'Strict Year-End Gate',
              'Tapping "End Year" on the Home Page is blocked if ANY tournament in ANY council is still ongoing. Finish or delete all active tournaments first.',
            ),
            _buildRuleBullet(
              'Permanent History Lock',
              'Once a tournament is finished or a calendar year ends, it becomes Read-Only forever—preserving historical points tables, scorecards, and frozen Hall of Fame honors.',
            ),
          ],
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 2: MATCH ENGINE & WHEELS
  // ===========================================================================
  Widget _buildMatchWheelsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      children: [
        _buildSectionCard(
          title: 'Pre-Match & Playing XI Rules',
          icon: Icons.sports_cricket,
          children: [
            _buildRuleBullet(
              'Strict 11-Player Rule',
              'Both teams must select exactly 11 players in their Playing XI before a match can start. You can save incomplete matchups as Scheduled Fixtures and finalize squads later.',
            ),
            _buildRuleBullet(
              'Points Table vs. Other Matches',
              'Matches created under a Group or League count toward the Points Table and NRR. Knockouts, Qualifiers, Semi Finals, Finals, and Series matches feed player/team stats & ratings without altering group standings.',
            ),
            _buildRuleBullet(
              'Auto-Save & Mid-Match Resume',
              'Every ball, bowler change, and undo step is immediately saved to SQLite. You can close the app mid-over and resume the exact ball later.',
            ),
          ],
        ),
        _buildSectionCard(
          title: 'The 5 Probability Wheels (Auto-Switching)',
          icon: Icons.track_changes_rounded,
          children: [
            _buildRuleBullet(
              '1. Balanced T20 Wheel',
              'Standard delivery wheel for normal T20 overs with realistic dot, single, boundary, extra, and wicket probabilities.',
            ),
            _buildRuleBullet(
              '2. Finisher T20 Wheel',
              'High-risk, high-reward wheel with boosted 4s, 6s, and wicket weight. Automatically activates in: (a) Super Overs, (b) Free Hits, (c) Death Overs (19th & 20th over for any batter), and (d) 18th over if the striker is a Finisher OR has already scored 50+ runs.',
            ),
            _buildRuleBullet(
              '3. Bowlers Batting Wheel',
              'Pure bowlers stay locked to this realistic lower-order wheel (higher dot/out/single rates, rare boundaries)—even during death overs or Super Overs.',
            ),
            _buildRuleBullet(
              '4. Out Wheel',
              'Triggers automatically whenever a legal delivery lands on "Out". Decides between Bowled, Catch, Stumped, LBW, and Run Out.',
            ),
            _buildRuleBullet(
              '5. PCO Fielder Wheel (1–11)',
              'Triggers automatically on Catch or Run Out to pick which fielding player (#1 to #11 in the bowling XI) earns the catch or run-out credit. Stumpings automatically credit the designated WK.',
            ),
          ],
        ),
        _buildSectionCard(
          title: 'Special Match Mechanics',
          icon: Icons.bolt_rounded,
          children: [
            _buildRuleBullet(
              'No Ball & Free Hit',
              'Landing on No Ball adds +1 extra run, does not count as a legal ball, and activates a Free Hit on the next legal delivery. If a Wide is bowled during a Free Hit, the Free Hit carries forward. Landing "Out" on a Free Hit converts safely into a Dot ball.',
            ),
            _buildRuleBullet(
              'Bowler Quota',
              'Each bowler is capped at Overs Limit ÷ 5 (rounded up, e.g., 4 overs in a 20-over match) and cannot bowl consecutive overs.',
            ),
            _buildRuleBullet(
              'Super Over Rules',
              'When scores finish level, choose Keep as Tie or play a 1-over Super Over (2 wickets max). Dismissed batters and used bowlers cannot repeat in subsequent Super Overs. Super Over runs/wickets decide the winner, but are strictly excluded from official career averages and NRR.',
            ),
            _buildRuleBullet(
              'Undo & Abandon',
              'Up to 50 steps of full state Undo are available while live. Abandoning a match locks it as No Result while recording all runs, wickets, and balls played up to that point.',
            ),
          ],
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 3: POINTS TABLE & ICC NRR
  // ===========================================================================
  Widget _buildPointsNrrTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      children: [
        _buildSectionCard(
          title: 'Points Allocation & Tie-Breakers',
          icon: Icons.leaderboard_outlined,
          children: [
            _buildKeyValTable([
              ['Match Win (Normal or Super Over)', '2 Points'],
              ['Match Tied (No Super Over)', '1 Point Each'],
              ['Abandoned / No Result', '1 Point Each'],
              ['Match Loss', '0 Points'],
            ]),
            _buildRuleBullet(
              'Standings Sort Order',
              'Teams are ranked strictly by: (1) Total Points, (2) Net Run Rate (NRR), (3) Total Wins, and (4) Alphabetical Name.',
            ),
            _buildRuleBullet(
              'Top-3 Podium & (Q)/(E) Tags',
              'Ranks 1, 2, and 3 are highlighted in Gold, Silver, and Bronze. Tap any row in an ongoing tournament to cycle Qualified (Q) and Eliminated (E) tags.',
            ),
          ],
        ),
        _buildSectionCard(
          title: 'Exact ICC Net Run Rate (NRR) Math',
          icon: Icons.calculate_outlined,
          children: [
            _buildFormulaBox(
              'ICC NRR Formula',
              'NRR = (Total Runs Scored ÷ Effective Overs Faced) − (Total Runs Conceded ÷ Effective Overs Bowled)',
              note: 'Calculated strictly across finalized main-match innings (is_super_over = 0).',
            ),
            _buildRuleBullet(
              'All-Out Full-Quota Rule',
              'Just like official ICC regulations, if a team is bowled All Out before finishing their overs, their overs faced are counted as the FULL match overs limit (e.g., 20.0 overs in T20) rather than when the 10th wicket fell.',
            ),
            _buildRuleBullet(
              'Exclusions',
              'Abandoned / No Result matches and Super Over innings are excluded from NRR calculations so rain-offs and 1-over tie-breakers never distort the table.',
            ),
          ],
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 4: THE 4-TIER RATING SYSTEM (DETAILED MANUAL)
  // ===========================================================================
  Widget _buildRatingsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      children: [
        _buildSectionCard(
          title: 'Tier 1 — Match Impact Rating & POTM',
          icon: Icons.workspace_premium,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'Every player earns a live Match Impact score calculated from Batting, Bowling, Fielding, and a subtle Winning-Team edge. When the match completes, the #1 scorer automatically wins Player of the Match (POTM).',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.45,
                ),
              ),
            ),
            const Text(
              'BATTING IMPACT POINTS',
              style: TextStyle(
                color: AppColors.champagne,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 6),
            _buildKeyValTable([
              ['Every Run Scored', '+1.0 pt'],
              ['Boundary Bonus (4 / 6)', '+1.0 / +2.0 pts'],
              [
                'Milestones (30+ / 50+ / 100+)',
                '+8 / +16 / +30 pts (highest tier)',
              ],
              ['Duck Penalty (Out on 0)', '−4.0 pts'],
              ['T20 SR ≥ 170 / 150 / 130 (min 10b)', '+12 / +8 / +4 pts'],
              ['T20 SR < 100 / < 80 (min 10b)', '−6 / −10 pts'],
            ]),
            const Text(
              'BOWLING & FIELDING IMPACT POINTS',
              style: TextStyle(
                color: AppColors.champagne,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 6),
            _buildKeyValTable([
              ['Every Wicket Taken', '+24.0 pts'],
              ['Every Maiden Over', '+12.0 pts'],
              ['Haul Bonus (3W / 4W / 5W+)', '+8 / +16 / +25 pts'],
              ['T20 Eco ≤ 5.0 / ≤ 6.5 / ≤ 7.5 (min 2 ov)', '+14 / +9 / +4 pts'],
              ['T20 Eco ≥ 10.0 / ≥ 12.0 (min 2 ov)', '−6 / −10 pts'],
              ['Catch / Run Out / Stumping', '+8 / +10 / +12 pts'],
              ['Winning Side Bonus (if participated)', '+3.0 pts'],
            ]),
          ],
        ),
        _buildSectionCard(
          title: 'Tier 2 — Tournament Rating (POTT)',
          icon: Icons.emoji_events_outlined,
          children: [
            _buildFormulaBox(
              'Per-Match POTT Contribution',
              '(Match Rating × Stage Multiplier) + Consistency Bonus + POTM Bonus',
              note: 'Stage Multipliers: Group/League = 1.00×  •  Knockouts = 1.15×  •  Final = 1.25×',
            ),
            _buildRuleBullet(
              'Consistency & POTM Rewards',
              'Scoring 35+ impact points in a match adds +2.5 consistency points, and winning Player of the Match adds +10.0 bonus points—rewarding clutch big-game performers.',
            ),
          ],
        ),
        _buildSectionCard(
          title: 'Tier 3 — Team Star Players',
          icon: Icons.star_outline_rounded,
          children: [
            _buildFormulaBox(
              'Team Star Rating',
              'Total Match Rating + (Average Match Rating × 1.25)',
              note: 'Powers Team Overview -> Top Performers across both Recent 5 team matches and All Time.',
            ),
            _buildRuleBullet(
              'Balanced Selection',
              'Combines cumulative output with per-match quality so both consistent regulars and high-impact stars rank accurately.',
            ),
          ],
        ),
        _buildSectionCard(
          title: 'Tier 4 — Official ICC Council Rankings (0–1000)',
          icon: Icons.military_tech_outlined,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'Computed chronologically from every completed match in a council (strictly separated by format). Peak Ratings are permanently tracked.',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.45,
                ),
              ),
            ),
            _buildFormulaBox(
              'Team Rankings (Chronological Elo)',
              'Start at 500  •  Update: K × (Actual − Expected)',
              note: 'K = 38 × Stage Mult (1.0–1.25) × Victory Margin Mult (1.0–1.25). Beating a stronger team yields a bigger jump. Super Over = 0.85/0.15; Abandoned = unchanged.',
            ),
            _buildFormulaBox(
              'Batting & Bowling Rankings (0–1000 EMA)',
              'Rating = (Prior × 0.80) + (Match Performance × Opp Strength × Stage × 0.20)',
              note: 'Early-career ramp: (Matches + 2) ÷ 10 (full 100% rating unlocked after 8 innings so 1 fluke game never hits 900). Missing a team match applies a gentle 1.5% inactivity decay.',
            ),
            _buildFormulaBox(
              'All-Rounder Rankings (Official ICC Formula)',
              'All-Rounder Rating = (Batting Rating × Bowling Rating) ÷ 1000',
              note: 'Requires active appearances with both bat and ball. True elite all-rounders sit in the 350–650+ band, mirroring real ICC tables.',
            ),
          ],
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 5: STATS ENGINE & CUTOFFS
  // ===========================================================================
  Widget _buildStatsCutoffsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      children: [
        _buildSectionCard(
          title: '6-Layer Stats Architecture',
          icon: Icons.bar_chart_rounded,
          children: [
            _buildRuleBullet(
              'Finalized-Match Integrity',
              'Only Completed and Abandoned matches feed official stats. Ongoing live matches never pollute career or council leaderboards until finalized.',
            ),
            _buildRuleBullet(
              '58 Swipeable Leaderboards',
              '36 Player tabs (Batting, Bowling, Fielding, Impact & Rankings) + 22 Team tabs (Results, Team Batting, Bowling & Victory Margins), capped at Top 100 with Gold/Silver/Bronze podium cards and a 1-tap ≡ Jump Menu.',
            ),
            _buildRuleBullet(
              'Player Profile, Insights & Compare',
              'Tap any player anywhere in the app to open their Global Career Profile—filterable by Council, Team, Competition, Format, Year, and Stage—complete with Stage/Win Splits, Dismissal Breakdown, Opponent Records, and Global Player-vs-Player Compare.',
            ),
          ],
        ),
        _buildSectionCard(
          title: 'Minimum Qualification Cutoffs (T20)',
          icon: Icons.filter_alt_outlined,
          children: [
            _buildKeyValTable([
              [
                'Batting Average (Tour / Year / Team)',
                '≥ 2 Inn & ≥ 1 Dismissal',
              ],
              [
                'Batting Average (Council All-Time)',
                '≥ 5 Inn & ≥ 3 Dismissals',
              ],
              ['Batting SR & Boundary % (Tour / Year)', '≥ 20 Balls Faced'],
              [
                'Batting SR & Boundary % (Council All-Time)',
                '≥ 60 Balls Faced',
              ],
              ['Best Innings Strike Rate', '≥ 10 Balls in an Innings'],
              ['Bowling Economy (Tour / Year / Team)', '≥ 4 Overs Bowled'],
              ['Bowling Economy (Council All-Time)', '≥ 12 Overs Bowled'],
              [
                'Bowling Average & Strike Rate',
                '≥ 2 Wkts (Tour) / ≥ 5 Wkts (All-Time)',
              ],
              [
                'Team Win %, RPO & Economy',
                '≥ 2 Matches (Tour) / ≥ 5 (All-Time)',
              ],
            ]),
            _buildRuleBullet(
              'Early-Season Relaxation',
              'If a brand-new tournament or council has fewer than 3 qualifiers under the strict cutoff, the leaderboard temporarily relaxes to 1 innings / 6 balls with an "Early stats" note until 3+ players qualify.',
            ),
          ],
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 6: AWARDS, HALL OF FAME & BACKUP
  // ===========================================================================
  Widget _buildAwardsBackupTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      children: [
        _buildSectionCard(
          title: '100% Engine-Calculated Honors',
          icon: Icons.auto_awesome,
          children: [
            _buildRuleBullet(
              'Tournament Ceremony (Up to 10 Honors)',
              'Finishing a tournament permanently freezes: Tournament Champion, Player of the Tournament (POTT), Golden Bat, Golden Ball, Super Striker, Maximum Sixes, Mr. Economical, Safe Hands, Innings of the Tournament, and Spell of the Tournament.',
            ),
            _buildRuleBullet(
              'Annual Ceremony (Up to 10 Honors per Format)',
              'Ending a calendar year awards format-separated honors for every active council: Cricketer of the Year, Team of the Year, Batter, Bowler, All-Rounder, Run Machine, Wicket King, Explosive Striker, Fielder, and Match-Winner of the Year.',
            ),
            _buildRuleBullet(
              'Frozen Forever',
              'Once awarded, Hall of Fame plaques are permanently engraved into the council archive and each player\'s personal Trophy Cabinet.',
            ),
          ],
        ),
        _buildSectionCard(
          title: 'Single-File Offline Backup (.scoresim)',
          icon: Icons.backup_outlined,
          children: [
            _buildRuleBullet(
              'Everything in One File',
              'Exporting from the Home Page bundles your entire SQLite database (all councils, teams, global player IDs, ongoing & finished matches, full ball-by-ball commentary logs, worm/Manhattan charts, ratings, and awards) PLUS every custom logo, player photo, and tournament banner into a single .scoresim file.',
            ),
            _buildRuleBullet(
              'Uninstall & Device-Switch Safe',
              'Save your .scoresim file to your phone\'s Downloads folder, SD card, or cloud drive. Even after uninstalling and reinstalling Score Sim, importing that single file restores 100% of your data and images automatically.',
            ),
            _buildRuleBullet(
              'Built-In Rollback Safety',
              'Restoring verifies the archive and SQLite integrity first and keeps an automatic temporary rollback copy so an invalid file can never damage your live universe.',
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Score Sim Rulebook',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            Text(
              'Complete Rules, Wheels, 4-Tier Ratings & System Guide',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: AppColors.gold,
          indicatorWeight: 2.5,
          labelColor: AppColors.gold,
          unselectedLabelColor: AppColors.textMuted,
          dividerColor: AppColors.goldBorder,
          labelStyle: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
          tabs: const [
            Tab(text: 'UNIVERSE'),
            Tab(text: 'MATCH & WHEELS'),
            Tab(text: 'POINTS & NRR'),
            Tab(text: '4-TIER RATINGS'),
            Tab(text: 'STATS & CUTOFFS'),
            Tab(text: 'AWARDS & BACKUP'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildUniverseTab(),
          _buildMatchWheelsTab(),
          _buildPointsNrrTab(),
          _buildRatingsTab(),
          _buildStatsCutoffsTab(),
          _buildAwardsBackupTab(),
        ],
      ),
    );
  }
}
