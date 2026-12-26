import 'match.dart';

enum AwardScope {
  tournament,
  annual;

  String get label => switch (this) {
    AwardScope.tournament => 'Tournament Honor',
    AwardScope.annual => 'Annual Ceremony',
  };

  static AwardScope fromString(String value) {
    return AwardScope.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AwardScope.tournament,
    );
  }
}

enum AwardRecipientType {
  player,
  team;

  static AwardRecipientType fromString(String value) {
    return AwardRecipientType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AwardRecipientType.player,
    );
  }
}

class AwardRecord {
  final int? id;
  final int councilId;
  final String
  councilName; // Optional joined display name for Year-End ceremony
  final int year;
  final int? editionId;
  final String? editionName;
  final String format; // 't20', 'odi', 'test', 'all'
  final AwardScope scope;
  final String awardType;
  final String awardTitle;
  final AwardRecipientType recipientType;
  final int recipientId;
  final String recipientName;
  final String recipientSub;
  final String? recipientImage;
  final int recipientJersey;
  final String statHeadline;
  final String statDetails;
  final int prestigeRank;
  final DateTime createdAt;

  const AwardRecord({
    this.id,
    required this.councilId,
    this.councilName = '',
    required this.year,
    this.editionId,
    this.editionName,
    this.format = 'all',
    required this.scope,
    required this.awardType,
    required this.awardTitle,
    required this.recipientType,
    required this.recipientId,
    required this.recipientName,
    this.recipientSub = '',
    this.recipientImage,
    this.recipientJersey = 0,
    required this.statHeadline,
    required this.statDetails,
    this.prestigeRank = 50,
    required this.createdAt,
  });

  bool get isTeamAward => recipientType == AwardRecipientType.team;
  bool get isAnnual => scope == AwardScope.annual;
  bool get isChampion => awardType == 'champion';

  String get formatLabel => switch (format) {
    't20' => 'T20',
    'odi' => 'ODI',
    'test' => 'TEST',
    _ => 'ALL FORMATS',
  };

  String get ceremonyBanner {
    if (isAnnual) {
      return 'YEAR $year  •  $formatLabel ANNUAL CEREMONY';
    }
    final ed = (editionName != null && editionName!.isNotEmpty)
        ? editionName!.toUpperCase()
        : 'TOURNAMENT';
    return '$ed  •  YEAR $year';
  }

  DbRow toDbRow() => <String, dynamic>{
    if (id != null) 'id': id,
    'council_id': councilId,
    'year': year,
    'edition_id': editionId,
    'edition_name': editionName,
    'format': format,
    'scope': scope.name,
    'award_type': awardType,
    'award_title': awardTitle,
    'recipient_type': recipientType.name,
    'recipient_id': recipientId,
    'recipient_name': recipientName,
    'recipient_sub': recipientSub,
    'recipient_image': recipientImage,
    'recipient_jersey': recipientJersey,
    'stat_headline': statHeadline,
    'stat_details': statDetails,
    'prestige_rank': prestigeRank,
    'created_at': createdAt.toIso8601String(),
  };

  factory AwardRecord.fromMap(DbRow map) {
    return AwardRecord(
      id: (map['id'] as num?)?.toInt(),
      councilId: (map['council_id'] as num).toInt(),
      councilName: (map['council_name'] as String?) ?? '',
      year: (map['year'] as num).toInt(),
      editionId: (map['edition_id'] as num?)?.toInt(),
      editionName: map['edition_name'] as String?,
      format: (map['format'] as String?) ?? 'all',
      scope: AwardScope.fromString((map['scope'] as String?) ?? 'tournament'),
      awardType: (map['award_type'] as String?) ?? '',
      awardTitle: (map['award_title'] as String?) ?? '',
      recipientType: AwardRecipientType.fromString(
        (map['recipient_type'] as String?) ?? 'player',
      ),
      recipientId: (map['recipient_id'] as num).toInt(),
      recipientName: (map['recipient_name'] as String?) ?? '',
      recipientSub: (map['recipient_sub'] as String?) ?? '',
      recipientImage: map['recipient_image'] as String?,
      recipientJersey: (map['recipient_jersey'] as num?)?.toInt() ?? 0,
      statHeadline: (map['stat_headline'] as String?) ?? '',
      statDetails: (map['stat_details'] as String?) ?? '',
      prestigeRank: (map['prestige_rank'] as num?)?.toInt() ?? 50,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
