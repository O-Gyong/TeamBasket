import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/onboarding/onboarding_effect.dart';
import 'package:team_basket/features/onboarding/onboarding_intent.dart';
import 'package:team_basket/features/onboarding/onboarding_state.dart';

/// 로그인 후 첫 진입 온보딩 MVI Bloc (`docs/team-data-design.md` 7.1~7.3).
///
/// 판단 순서: 사용자 문서 → 약관 동의 → 소속 팀이 있으면 그 팀 열기 →
/// 가입 요청이 있으면 대기 화면 → 없으면 팀 만들기/참여 선택.
///
/// 이벤트는 들어온 순서대로 하나씩 처리합니다 (스트림 수신과 사용자 액션이 겹쳐도 상태가 꼬이지 않도록).
class OnboardingBloc
    extends MviBloc<OnboardingIntent, OnboardingState, OnboardingEffect> {
  OnboardingBloc({
    required this.user,
    required TeamRepository teamRepository,
    required TeamDataRepository teamDataRepository,
    this.loadTimeout = const Duration(seconds: 10),
    this.nameCheckTimeout = const Duration(seconds: 5),
  }) : _teams = teamRepository,
       _teamData = teamDataRepository,
       super(_initialState(teamDataRepository)) {
    on<OnboardingStarted>(_onStarted, transformer: _sequential);
    on<OnboardingRetried>(_onStarted, transformer: _sequential);
    on<OnboardingTermsToggled>(_onTermsToggled, transformer: _sequential);
    on<OnboardingTermsAccepted>(_onTermsAccepted, transformer: _sequential);
    on<OnboardingCreateSelected>(_onCreateSelected, transformer: _sequential);
    on<OnboardingJoinSelected>(_onJoinSelected, transformer: _sequential);
    on<OnboardingBackToChoice>(_onBackToChoice, transformer: _sequential);
    on<OnboardingTeamNameSubmitted>(
      _onTeamNameSubmitted,
      transformer: _sequential,
    );
    on<OnboardingTeamNameEdited>(_onTeamNameEdited, transformer: _sequential);
    on<OnboardingDuplicateNameConfirmed>(
      _onDuplicateNameConfirmed,
      transformer: _sequential,
    );
    on<OnboardingInviteCodeSubmitted>(
      _onInviteCodeSubmitted,
      transformer: _sequential,
    );
    on<OnboardingInviteCodeEdited>(
      _onInviteCodeEdited,
      transformer: _sequential,
    );
    on<OnboardingJoinConfirmed>(_onJoinConfirmed, transformer: _sequential);
    on<OnboardingJoinRequestDismissed>(
      _onJoinRequestDismissed,
      transformer: _sequential,
    );
    on<OnboardingMembershipsChanged>(
      _onMembershipsChanged,
      transformer: _sequential,
    );
    on<OnboardingJoinRequestsChanged>(
      _onJoinRequestsChanged,
      transformer: _sequential,
    );
    on<OnboardingStreamFailed>(_onStreamFailed, transformer: _sequential);
  }

  /// 로그인한 사용자.
  final AuthUser user;

  /// 소속 팀·가입 요청을 이 시간 안에 못 받으면 실패 화면을 보여 줍니다 (오프라인 등).
  /// 늦게라도 결과가 오면 그때 다음 단계로 넘어갑니다.
  final Duration loadTimeout;

  /// 같은 이름의 팀 확인을 기다리는 최대 시간. 넘기면 안내 없이 팀을 만듭니다.
  final Duration nameCheckTimeout;
  final TeamRepository _teams;
  final TeamDataRepository _teamData;

  StreamSubscription<List<TeamMember>>? _membershipSub;
  StreamSubscription<List<JoinRequest>>? _requestSub;
  bool _membershipsLoaded = false;
  bool _requestsLoaded = false;

  /// 서버에서 내 소속으로 확인된 적 있는 팀 (내보내짐 감지용).
  final Set<String> _confirmedTeamIds = {};

  /// 방금 만든 팀. 소속 목록 스트림에 아직 안 보여도 닫지 않습니다.
  String? _createdTeamId;

  /// 이 사용자로 원격 동기화를 연(`openTeam`) 팀.
  ///
  /// 캐시 복원으로 화면에 보이는 팀([OnboardingState.readyTeamId])과 다를 수 있습니다.
  /// 복원만 된 팀은 원격 구독·저장이 꺼져 있으므로 반드시 열어야 합니다.
  String? _openedTeamId;

  Timer? _loadTimer;

  /// 로그아웃 등으로 닫히기 시작했는지.
  ///
  /// [isClosed]는 구독 정리가 끝난 뒤에, `emit.isDone`은 처리 중인 이벤트가 끝난 뒤에야
  /// `true`가 되므로, 처리 중인 이벤트는 [close] 시작과 동시에 켜지는 이 값으로 확인합니다.
  bool _isClosing = false;

  /// 마지막 팀 캐시가 있으면 확인 전이라도 바로 앱 본문을 보여 줍니다 (오프라인 우선).
  static OnboardingState _initialState(TeamDataRepository teamData) {
    final restored = teamData.currentTeamId;
    return restored == null
        ? const OnboardingState()
        : OnboardingState(step: OnboardingStep.ready, readyTeamId: restored);
  }

  static Stream<E> _sequential<E>(
    Stream<E> events,
    Stream<E> Function(E) mapper,
  ) => events.asyncExpand(mapper);

  Future<void> _onStarted(
    OnboardingIntent event,
    Emitter<OnboardingState> emit,
  ) async {
    await _cancelSubscriptions();
    _membershipsLoaded = false;
    _requestsLoaded = false;
    final restored = state.step == OnboardingStep.ready
        ? state.readyTeamId
        : null;
    if (restored != null && _openedTeamId != restored) {
      // 캐시로 복원한 팀은 원격 동기화가 꺼져 있습니다. 바로 열어 실시간 구독과 저장을 켭니다.
      // 오프라인이면 Firestore가 쓰기를 보관했다가 연결되면 보냅니다.
      // 소속이 아니게 됐다면 아래 소속 확인(_resolve)에서 닫습니다.
      await _teamData.openTeam(teamId: restored, uid: user.uid);
      _openedTeamId = restored;
    } else if (state.step != OnboardingStep.ready) {
      emit(state.copyWith(step: OnboardingStep.loading, clearFormError: true));
    }

    final UserProfile profile;
    try {
      profile = await _teams.ensureUserProfile(user);
    } on TeamException catch (e) {
      // 오프라인이어도 마지막 팀 캐시로 계속 쓸 수 있으면 그대로 둡니다.
      if (state.step != OnboardingStep.ready) {
        emit(
          state.copyWith(
            step: OnboardingStep.failure,
            failureMessage: e.message,
          ),
        );
      }
      return;
    }
    emit(state.copyWith(profile: profile));

    _membershipSub = _teams
        .watchMyMemberships(user.uid)
        .listen(
          (list) => _dispatchIfOpen(OnboardingMembershipsChanged(list)),
          onError: (Object e) => _dispatchIfOpen(
            OnboardingStreamFailed(e is TeamException ? e.message : '$e'),
          ),
        );
    _requestSub = _teams
        .watchMyJoinRequests(user.uid)
        .listen(
          (list) => _dispatchIfOpen(OnboardingJoinRequestsChanged(list)),
          onError: (Object e) => _dispatchIfOpen(
            OnboardingStreamFailed(e is TeamException ? e.message : '$e'),
          ),
        );
    _startLoadTimer();
    await _resolve(emit);
  }

  /// 로딩 화면에서 소속 팀·가입 요청을 기다리는 시간을 셉니다.
  void _startLoadTimer() {
    _loadTimer?.cancel();
    _loadTimer = Timer(loadTimeout, () {
      if (_membershipsLoaded && _requestsLoaded) return;
      if (state.step != OnboardingStep.loading) return;
      _dispatchIfOpen(
        const OnboardingStreamFailed(
          '팀 정보를 확인하지 못했습니다. 네트워크 연결을 확인한 뒤 다시 시도하세요.',
        ),
      );
    });
  }

  void _dispatchIfOpen(OnboardingIntent intent) {
    if (!isClosed) dispatch(intent);
  }

  void _onTermsToggled(
    OnboardingTermsToggled event,
    Emitter<OnboardingState> emit,
  ) {
    emit(state.copyWith(termsChecked: event.checked));
  }

  Future<void> _onTermsAccepted(
    OnboardingTermsAccepted event,
    Emitter<OnboardingState> emit,
  ) async {
    final profile = state.profile;
    if (profile == null || !state.termsChecked || state.isSubmitting) return;
    emit(state.copyWith(isSubmitting: true));
    try {
      await _teams.acceptTerms(
        uid: user.uid,
        version: TermsPolicy.currentVersion,
      );
    } on TeamException catch (e) {
      emit(state.copyWith(isSubmitting: false));
      emitEffect(OnboardingShowMessageEffect(e.message));
      return;
    }
    emit(
      state.copyWith(
        isSubmitting: false,
        profile: profile.copyWith(
          termsAcceptedAt: DateTime.now(),
          termsVersion: TermsPolicy.currentVersion,
        ),
        step: OnboardingStep.loading,
      ),
    );
    _startLoadTimer();
    await _resolve(emit);
  }

  void _onCreateSelected(
    OnboardingCreateSelected event,
    Emitter<OnboardingState> emit,
  ) {
    emit(
      state.copyWith(
        step: OnboardingStep.createTeam,
        clearFormError: true,
        clearDuplicateTeamName: true,
      ),
    );
  }

  void _onJoinSelected(
    OnboardingJoinSelected event,
    Emitter<OnboardingState> emit,
  ) {
    emit(
      state.copyWith(
        step: OnboardingStep.joinTeam,
        clearFormError: true,
        clearDuplicateTeamName: true,
        clearInvitePreview: true,
      ),
    );
  }

  void _onBackToChoice(
    OnboardingBackToChoice event,
    Emitter<OnboardingState> emit,
  ) {
    if (state.isSubmitting) return;
    emit(
      state.copyWith(
        step: OnboardingStep.choose,
        clearFormError: true,
        clearDuplicateTeamName: true,
        clearInvitePreview: true,
      ),
    );
  }

  Future<void> _onTeamNameSubmitted(
    OnboardingTeamNameSubmitted event,
    Emitter<OnboardingState> emit,
  ) async {
    if (state.isSubmitting) return;
    final error = TeamNames.validate(event.name);
    if (error != null) {
      emit(state.copyWith(formError: error));
      return;
    }
    emit(
      state.copyWith(
        isSubmitting: true,
        clearFormError: true,
        clearDuplicateTeamName: true,
      ),
    );
    final taken = await _isTeamNameTaken(event.name);
    // 확인하는 동안 로그아웃했거나(Bloc 닫힘) 다른 팀이 열렸으면(가입 수락 등)
    // 팀을 만들지 않습니다.
    if (_isClosing || state.step != OnboardingStep.createTeam) return;
    if (taken) {
      emit(
        state.copyWith(
          isSubmitting: false,
          duplicateTeamName: event.name.trim(),
        ),
      );
      return;
    }
    await _createTeam(event.name, emit);
  }

  /// 안내용 확인이므로 실패하거나 늦으면 팀 만들기를 막지 않습니다.
  Future<bool> _isTeamNameTaken(String name) async {
    try {
      return await _teams.isTeamNameTaken(name).timeout(nameCheckTimeout);
    } on Exception catch (e) {
      debugPrint('팀 이름 중복 확인 실패: $e');
      return false;
    }
  }

  void _onTeamNameEdited(
    OnboardingTeamNameEdited event,
    Emitter<OnboardingState> emit,
  ) {
    if (state.duplicateTeamName == null && state.formError == null) return;
    emit(state.copyWith(clearDuplicateTeamName: true, clearFormError: true));
  }

  Future<void> _onDuplicateNameConfirmed(
    OnboardingDuplicateNameConfirmed event,
    Emitter<OnboardingState> emit,
  ) async {
    final name = state.duplicateTeamName;
    if (name == null ||
        state.isSubmitting ||
        state.step != OnboardingStep.createTeam) {
      return;
    }
    emit(state.copyWith(isSubmitting: true, clearFormError: true));
    await _createTeam(name, emit);
  }

  Future<void> _createTeam(String name, Emitter<OnboardingState> emit) async {
    final Team team;
    try {
      team = await _teams.createTeam(owner: user, name: name);
    } on TeamException catch (e) {
      emit(state.copyWith(isSubmitting: false, formError: e.message));
      return;
    }
    // 만드는 동안 로그아웃했으면 이전 사용자로 팀을 열지 않습니다.
    if (_isClosing) return;
    _createdTeamId = team.id;
    await _enterTeam(team.id, emit, seedDefaults: true);
    emitEffect(OnboardingShowMessageEffect("'${team.name}' 팀을 만들었습니다."));
  }

  Future<void> _onInviteCodeSubmitted(
    OnboardingInviteCodeSubmitted event,
    Emitter<OnboardingState> emit,
  ) async {
    if (state.isSubmitting) return;
    final code = InviteCodes.normalize(event.code);
    if (code == null) {
      emit(
        state.copyWith(
          formError: '초대 코드는 영문 대문자와 숫자 ${InviteCodes.length}자리입니다.',
          clearInvitePreview: true,
        ),
      );
      return;
    }
    emit(
      state.copyWith(
        isSubmitting: true,
        clearFormError: true,
        clearInvitePreview: true,
      ),
    );
    final InviteCodeInfo? invite;
    try {
      invite = await _teams.lookupInviteCode(code);
    } on TeamException catch (e) {
      emit(state.copyWith(isSubmitting: false, formError: e.message));
      return;
    }
    if (invite == null) {
      emit(state.copyWith(isSubmitting: false, formError: '존재하지 않는 초대 코드입니다.'));
      return;
    }
    // 이미 멤버인 팀이면 요청 없이 바로 들어갑니다 (7.3).
    if (state.memberships.any((m) => m.teamId == invite!.teamId)) {
      await _enterTeam(invite.teamId, emit);
      return;
    }
    emit(state.copyWith(isSubmitting: false, invitePreview: invite));
  }

  /// 확인한 뒤 코드를 고치면 이전 팀 미리보기를 지워 잘못된 팀에 요청하지 않게 합니다.
  void _onInviteCodeEdited(
    OnboardingInviteCodeEdited event,
    Emitter<OnboardingState> emit,
  ) {
    if (state.invitePreview == null && state.formError == null) return;
    emit(state.copyWith(clearInvitePreview: true, clearFormError: true));
  }

  Future<void> _onJoinConfirmed(
    OnboardingJoinConfirmed event,
    Emitter<OnboardingState> emit,
  ) async {
    final invite = state.invitePreview;
    if (invite == null || state.isSubmitting) return;

    final existing = state.joinRequests
        .where((r) => r.teamId == invite.teamId)
        .firstOrNull;
    if (existing != null && existing.isPending) {
      emit(
        state.copyWith(step: OnboardingStep.waiting, clearInvitePreview: true),
      );
      return;
    }

    emit(state.copyWith(isSubmitting: true, clearFormError: true));
    try {
      await _teams.requestToJoin(user: user, invite: invite);
    } on TeamException catch (e) {
      emit(state.copyWith(isSubmitting: false, formError: e.message));
      return;
    }
    final request = JoinRequest(
      uid: user.uid,
      teamId: invite.teamId,
      teamName: invite.teamName,
      status: JoinRequestStatus.pending,
      displayName: user.displayName,
      photoUrl: user.photoUrl,
    );
    emit(
      state.copyWith(
        isSubmitting: false,
        step: OnboardingStep.waiting,
        clearInvitePreview: true,
        joinRequests: [
          request,
          ...state.joinRequests.where((r) => r.teamId != invite.teamId),
        ],
      ),
    );
  }

  Future<void> _onJoinRequestDismissed(
    OnboardingJoinRequestDismissed event,
    Emitter<OnboardingState> emit,
  ) async {
    final request = state.activeRequest;
    if (request == null || state.isSubmitting) return;
    emit(state.copyWith(isSubmitting: true));
    try {
      await _teams.deleteJoinRequest(uid: user.uid, teamId: request.teamId);
    } on TeamException catch (e) {
      emit(state.copyWith(isSubmitting: false));
      emitEffect(OnboardingShowMessageEffect(e.message));
      return;
    }
    final remaining = state.joinRequests
        .where((r) => r.teamId != request.teamId)
        .toList(growable: false);
    emit(
      state.copyWith(
        isSubmitting: false,
        joinRequests: remaining,
        step: remaining.isEmpty
            ? OnboardingStep.choose
            : OnboardingStep.waiting,
      ),
    );
    if (request.isPending) {
      emitEffect(const OnboardingShowMessageEffect('가입 요청을 취소했습니다.'));
    }
  }

  Future<void> _onMembershipsChanged(
    OnboardingMembershipsChanged event,
    Emitter<OnboardingState> emit,
  ) async {
    _membershipsLoaded = true;
    emit(state.copyWith(memberships: event.memberships));
    await _resolve(emit);
    _confirmedTeamIds
      ..clear()
      ..addAll(event.memberships.map((m) => m.teamId));
    if (_createdTeamId != null && _confirmedTeamIds.contains(_createdTeamId)) {
      _createdTeamId = null;
    }
  }

  Future<void> _onJoinRequestsChanged(
    OnboardingJoinRequestsChanged event,
    Emitter<OnboardingState> emit,
  ) async {
    _requestsLoaded = true;
    emit(state.copyWith(joinRequests: event.requests));
    await _resolve(emit);
  }

  void _onStreamFailed(
    OnboardingStreamFailed event,
    Emitter<OnboardingState> emit,
  ) {
    debugPrint('온보딩 구독 오류: ${event.message}');
    // 이미 팀을 쓰는 중이면 화면을 막지 않습니다 (오프라인 등).
    if (state.step == OnboardingStep.ready) return;
    emit(
      state.copyWith(
        step: OnboardingStep.failure,
        failureMessage: event.message,
        isSubmitting: false,
      ),
    );
  }

  /// 현재 정보로 보여 줄 단계를 정합니다.
  Future<void> _resolve(Emitter<OnboardingState> emit) async {
    final profile = state.profile;
    if (profile == null) return;
    if (!profile.hasAcceptedCurrentTerms) {
      if (state.step != OnboardingStep.terms) {
        emit(state.copyWith(step: OnboardingStep.terms));
      }
      return;
    }
    if (!_membershipsLoaded || !_requestsLoaded) return;

    // 지금 메모리에 올라온 팀 (원격으로 연 팀 또는 캐시로 복원한 팀).
    final loaded = _teamData.currentTeamId;
    final teamId = pickTeamToOpen(
      state.memberships,
      preferredTeamId: loaded ?? profile.currentTeamId,
    );
    if (teamId != null) {
      // 화면에 이미 보여도 원격으로 연 적이 없으면 엽니다 (캐시 복원·약관 재동의 후).
      if (teamId != _openedTeamId || state.step != OnboardingStep.ready) {
        await _enterTeam(teamId, emit);
      }
      return;
    }

    if (loaded != null) {
      // 방금 만든 팀은 소속 목록에 늦게 보일 수 있어 기다립니다.
      if (loaded == _createdTeamId) return;
      final wasMember = _confirmedTeamIds.contains(loaded);
      await _teamData.closeTeam(clearCache: true);
      _openedTeamId = null;
      if (wasMember) {
        emitEffect(
          const OnboardingShowMessageEffect('팀에서 나가게 되어 팀 화면을 닫았습니다.'),
        );
      }
    }

    final request = state.activeRequest;
    if (request != null) {
      emit(
        state.copyWith(step: OnboardingStep.waiting, clearReadyTeamId: true),
      );
    } else if (state.step != OnboardingStep.createTeam &&
        state.step != OnboardingStep.joinTeam) {
      emit(state.copyWith(step: OnboardingStep.choose, clearReadyTeamId: true));
    }
  }

  /// 팀을 열고 앱 본문으로 들어갑니다.
  Future<void> _enterTeam(
    String teamId,
    Emitter<OnboardingState> emit, {
    bool seedDefaults = false,
  }) async {
    await _teamData.openTeam(teamId: teamId, uid: user.uid);
    _openedTeamId = teamId;
    if (seedDefaults) await _teamData.seedDefaultData();
    emit(
      state.copyWith(
        step: OnboardingStep.ready,
        readyTeamId: teamId,
        isSubmitting: false,
        clearFormError: true,
        clearInvitePreview: true,
        clearDuplicateTeamName: true,
      ),
    );
    final profile = state.profile;
    if (profile != null && profile.currentTeamId != teamId) {
      emit(state.copyWith(profile: profile.copyWith(currentTeamId: teamId)));
      unawaited(
        _teams
            .setCurrentTeam(uid: user.uid, teamId: teamId)
            .catchError((Object e) => debugPrint('마지막 사용 팀 저장 실패: $e')),
      );
    }
  }

  Future<void> _cancelSubscriptions() async {
    _loadTimer?.cancel();
    _loadTimer = null;
    await _membershipSub?.cancel();
    await _requestSub?.cancel();
    _membershipSub = null;
    _requestSub = null;
  }

  @override
  Future<void> close() async {
    _isClosing = true;
    await _cancelSubscriptions();
    return super.close();
  }
}
