import 'package:equatable/equatable.dart';

/// 가입 요청 상태. 수락되면 요청 문서는 삭제되고 `members` 문서가 생깁니다.
enum JoinRequestStatus {
  pending('pending'),
  rejected('rejected');

  const JoinRequestStatus(this.id);

  /// Firestore `joinRequests.status`에 저장하는 값.
  final String id;

  static JoinRequestStatus fromId(Object? id) =>
      id == rejected.id ? rejected : pending;
}

/// 가입 요청 문서 `teams/{teamId}/joinRequests/{uid}` (요청자당 팀별 1건).
class JoinRequest extends Equatable {
  const JoinRequest({
    required this.uid,
    required this.teamId,
    required this.teamName,
    required this.status,
    this.displayName,
    this.photoUrl,
    this.requestedAt,
  });

  final String uid;
  final String teamId;

  /// 요청 시점 팀 이름 사본 (비멤버는 팀 문서를 읽을 수 없음).
  final String teamName;
  final JoinRequestStatus status;
  final String? displayName;
  final String? photoUrl;
  final DateTime? requestedAt;

  bool get isPending => status == JoinRequestStatus.pending;
  bool get isRejected => status == JoinRequestStatus.rejected;

  @override
  List<Object?> get props => [
    uid,
    teamId,
    teamName,
    status,
    displayName,
    photoUrl,
    requestedAt,
  ];
}

/// 초대 코드 조회 결과 `inviteCodes/{code}`.
class InviteCodeInfo extends Equatable {
  const InviteCodeInfo({
    required this.code,
    required this.teamId,
    required this.teamName,
  });

  final String code;
  final String teamId;
  final String teamName;

  @override
  List<Object?> get props => [code, teamId, teamName];
}
