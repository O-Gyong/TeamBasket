import 'package:equatable/equatable.dart';

/// 팀 내 역할 (`docs/team-data-design.md` 6장).
///
/// 첫 출시 UI는 [owner] / [member]만 노출하고, [manager]는 스키마에만 둡니다 (결정 D1).
enum TeamRole {
  owner('owner', '팀장'),
  manager('manager', '운영진'),
  member('member', '팀원');

  const TeamRole(this.id, this.label);

  /// Firestore `members.role`에 저장하는 값.
  final String id;

  /// 화면 표시용 이름.
  final String label;

  bool get isStaff => this == owner || this == manager;

  /// 알 수 없는 값은 가장 낮은 권한([member])으로 취급합니다.
  static TeamRole fromId(Object? id) {
    for (final role in values) {
      if (role.id == id) return role;
    }
    return member;
  }
}

/// 팀 문서 `teams/{teamId}`.
class Team extends Equatable {
  const Team({
    required this.id,
    required this.name,
    required this.ownerUid,
    required this.inviteCode,
    this.logoUrl,
    this.memberCount = 1,
  });

  final String id;
  final String name;
  final String ownerUid;
  final String inviteCode;
  final String? logoUrl;
  final int memberCount;

  @override
  List<Object?> get props => [
    id,
    name,
    ownerUid,
    inviteCode,
    logoUrl,
    memberCount,
  ];
}

/// 팀 멤버 문서 `teams/{teamId}/members/{uid}`.
///
/// 내 소속 팀은 `members` 컬렉션 그룹 쿼리(`uid` 필드)로 찾습니다.
class TeamMember extends Equatable {
  const TeamMember({
    required this.uid,
    required this.teamId,
    required this.role,
    this.displayName,
    this.photoUrl,
    this.playerId,
    this.joinedAt,
  });

  final String uid;
  final String teamId;
  final TeamRole role;
  final String? displayName;
  final String? photoUrl;

  /// 연결된 로스터 선수 ID (결정 D3: 필드만 예약).
  final String? playerId;
  final DateTime? joinedAt;

  @override
  List<Object?> get props => [
    uid,
    teamId,
    role,
    displayName,
    photoUrl,
    playerId,
    joinedAt,
  ];
}
