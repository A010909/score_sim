import '../wheel/wheel_selector.dart';

enum PlayerRole {
  batsman,
  wkBatsman,
  allRounder,
  bowler;

  String get label => switch (this) {
    PlayerRole.batsman => 'Batsman',
    PlayerRole.wkBatsman => 'WK-Batsman',
    PlayerRole.allRounder => 'All-Rounder',
    PlayerRole.bowler => 'Bowler',
  };

  static PlayerRole fromString(String value) {
    return PlayerRole.values.firstWhere(
      (e) => e.name == value,
      orElse: () => PlayerRole.batsman,
    );
  }
}

class Player {
  final int? id;
  final String name;
  final PlayerRole role;
  final BatterRole
  battingStyle; // balanced, finisher, bowler (Wheel Engine compatible)
  final int jerseyNumber;
  final String? photoPath;
  final DateTime createdAt;

  const Player({
    this.id,
    required this.name,
    required this.role,
    required this.battingStyle,
    required this.jerseyNumber,
    this.photoPath,
    required this.createdAt,
  });

  String get battingStyleLabel => switch (battingStyle) {
    BatterRole.balanced => 'Balanced',
    BatterRole.finisher => 'Finisher',
    BatterRole.bowler => 'Bowler',
  };

  Player copyWith({
    int? id,
    String? name,
    PlayerRole? role,
    BatterRole? battingStyle,
    int? jerseyNumber,
    String? photoPath,
    bool clearPhoto = false,
    DateTime? createdAt,
  }) {
    return Player(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      battingStyle: battingStyle ?? this.battingStyle,
      jerseyNumber: jerseyNumber ?? this.jerseyNumber,
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'role': role.name,
      'batting_style': battingStyle.name,
      'jersey_number': jerseyNumber,
      'photo_path': photoPath,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Player.fromMap(Map<String, dynamic> map) {
    final styleStr = (map['batting_style'] as String?) ?? 'balanced';
    final style = BatterRole.values.firstWhere(
      (e) => e.name == styleStr,
      orElse: () => BatterRole.balanced,
    );

    return Player(
      id: map['id'] as int?,
      name: map['name'] as String,
      role: PlayerRole.fromString((map['role'] as String?) ?? 'batsman'),
      battingStyle: style,
      jerseyNumber: (map['jersey_number'] as int?) ?? 0,
      photoPath: map['photo_path'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

/// Represents a global [Player] inside a specific Team's squad with team-scoped roles.
class TeamPlayer {
  final Player player;
  final int teamId;
  final bool isCaptain;
  final bool isViceCaptain;
  final bool isWicketKeeper;

  const TeamPlayer({
    required this.player,
    required this.teamId,
    this.isCaptain = false,
    this.isViceCaptain = false,
    this.isWicketKeeper = false,
  });

  factory TeamPlayer.fromJoinedMap(Map<String, dynamic> map) {
    return TeamPlayer(
      player: Player.fromMap(map),
      teamId: map['team_id'] as int,
      isCaptain: (map['is_captain'] as int? ?? 0) == 1,
      isViceCaptain: (map['is_vice_captain'] as int? ?? 0) == 1,
      isWicketKeeper: (map['is_wk'] as int? ?? 0) == 1,
    );
  }
}
