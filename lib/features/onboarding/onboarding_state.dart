import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/domain.dart';

/// 온보딩 단계 (`docs/team-data-design.md` 7.1~7.3).
enum OnboardingStep {
  /// 사용자 문서·소속 팀 확인 중.
  loading,

  /// 불러오기 실패 (다시 시도 가능).
  failure,

  /// 이용약관 동의.
  terms,

  /// 팀 만들기 / 초대 코드로 참여 선택.
  choose,

  /// 팀 이름 입력.
  createTeam,

  /// 초대 코드 입력·확인.
  joinTeam,

  /// 가입 요청 수락 대기 또는 거절 안내.
  waiting,

  /// 팀이 열려 앱 본문을 보여 주는 상태.
  ready,
}

/// 온보딩 MVI 단일 불변 UI 상태.
class OnboardingState extends Equatable {
  const OnboardingState({
    this.step = OnboardingStep.loading,
    this.profile,
    this.memberships = const [],
    this.joinRequests = const [],
    this.readyTeamId,
    this.termsChecked = false,
    this.isSubmitting = false,
    this.invitePreview,
    this.duplicateTeamName,
    this.formError,
    this.failureMessage,
  });

  final OnboardingStep step;
  final UserProfile? profile;
  final List<TeamMember> memberships;
  final List<JoinRequest> joinRequests;

  /// [OnboardingStep.ready]에서 열린 팀.
  final String? readyTeamId;
  final bool termsChecked;

  /// 서버 요청 진행 중 (버튼 로딩 표시·중복 제출 방지).
  final bool isSubmitting;

  /// 초대 코드 확인 결과 (가입 요청 전 팀 이름 확인용).
  final InviteCodeInfo? invitePreview;

  /// 같은 이름의 팀이 이미 있어 확인을 기다리는 팀 이름. 없으면 `null`.
  final String? duplicateTeamName;

  /// 입력 폼 아래에 보여 줄 오류.
  final String? formError;

  /// [OnboardingStep.failure] 화면의 안내 문구.
  final String? failureMessage;

  /// 대기 화면에 보여 줄 가입 요청.
  JoinRequest? get activeRequest => activeJoinRequest(joinRequests);

  OnboardingState copyWith({
    OnboardingStep? step,
    UserProfile? profile,
    List<TeamMember>? memberships,
    List<JoinRequest>? joinRequests,
    String? readyTeamId,
    bool clearReadyTeamId = false,
    bool? termsChecked,
    bool? isSubmitting,
    InviteCodeInfo? invitePreview,
    bool clearInvitePreview = false,
    String? duplicateTeamName,
    bool clearDuplicateTeamName = false,
    String? formError,
    bool clearFormError = false,
    String? failureMessage,
  }) {
    return OnboardingState(
      step: step ?? this.step,
      profile: profile ?? this.profile,
      memberships: memberships ?? this.memberships,
      joinRequests: joinRequests ?? this.joinRequests,
      readyTeamId: clearReadyTeamId ? null : (readyTeamId ?? this.readyTeamId),
      termsChecked: termsChecked ?? this.termsChecked,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      invitePreview: clearInvitePreview
          ? null
          : (invitePreview ?? this.invitePreview),
      duplicateTeamName: clearDuplicateTeamName
          ? null
          : (duplicateTeamName ?? this.duplicateTeamName),
      formError: clearFormError ? null : (formError ?? this.formError),
      failureMessage: failureMessage ?? this.failureMessage,
    );
  }

  @override
  List<Object?> get props => [
    step,
    profile,
    memberships,
    joinRequests,
    readyTeamId,
    termsChecked,
    isSubmitting,
    invitePreview,
    duplicateTeamName,
    formError,
    failureMessage,
  ];
}
