import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/team/team_effect.dart';
import 'package:team_basket/features/team/team_intent.dart';
import 'package:team_basket/features/team/team_state.dart';

/// 팀 관리 MVI Bloc (#19, `docs/team-data-design.md` 6장, 7.4 ~ 7.8).
///
/// - 팀 정보·내 역할은 [TeamDataRepository] 스냅샷에서, 멤버·가입 요청은 [TeamRepository]에서 받습니다.
/// - 가입 요청은 팀장·운영진일 때만 구독합니다 (팀원은 규칙상 읽을 수 없음).
/// - 열린 팀이 바뀌거나 닫히면(나가기·내보내짐·팀 삭제) 화면을 닫습니다.
/// - 이벤트는 들어온 순서대로 하나씩 처리합니다.
class TeamBloc extends MviBloc<TeamIntent, TeamState, TeamEffect> {
  TeamBloc({
    required String myUid,
    required TeamRepository teamRepository,
    required TeamDataRepository teamDataRepository,
    this.nameCheckTimeout = const Duration(seconds: 5),
  }) : _teams = teamRepository,
       _teamData = teamDataRepository,
       super(_initialState(myUid, teamDataRepository.currentSnapshot)) {
    on<TeamStarted>(_onStarted, transformer: _sequential);
    on<TeamSnapshotChanged>(_onSnapshotChanged, transformer: _sequential);
    on<TeamMembersChanged>(_onMembersChanged, transformer: _sequential);
    on<TeamRequestsChanged>(_onRequestsChanged, transformer: _sequential);
    on<TeamStreamFailed>(_onStreamFailed, transformer: _sequential);
    on<TeamAcceptRequested>(_onAcceptRequested, transformer: _sequential);
    on<TeamRejectRequested>(_onRejectRequested, transformer: _sequential);
    on<TeamCopyInviteCodeRequested>(
      _onCopyInviteCode,
      transformer: _sequential,
    );
    on<TeamRegenerateInviteCodeRequested>(
      (_, _) => _confirm(TeamConfirmAction.regenerateInviteCode),
      transformer: _sequential,
    );
    on<TeamRenameRequested>(_onRenameRequested, transformer: _sequential);
    on<TeamRenameSubmitted>(_onRenameSubmitted, transformer: _sequential);
    on<TeamDuplicateRenameConfirmed>(
      (event, emit) => _rename(event.name, emit),
      transformer: _sequential,
    );
    on<TeamRemoveMemberRequested>(
      (event, _) =>
          _confirm(TeamConfirmAction.removeMember, member: event.member),
      transformer: _sequential,
    );
    on<TeamTransferOwnershipRequested>(
      (event, _) =>
          _confirm(TeamConfirmAction.transferOwnership, member: event.member),
      transformer: _sequential,
    );
    on<TeamLeaveRequested>(
      (_, _) => _confirm(TeamConfirmAction.leaveTeam),
      transformer: _sequential,
    );
    on<TeamDeleteRequested>(
      (_, _) => _confirm(TeamConfirmAction.deleteTeam),
      transformer: _sequential,
    );
    on<TeamActionConfirmed>(_onActionConfirmed, transformer: _sequential);
  }

  /// 같은 이름의 팀 확인을 기다리는 최대 시간. 넘기면 안내 없이 이름을 바꿉니다.
  final Duration nameCheckTimeout;
  final TeamRepository _teams;
  final TeamDataRepository _teamData;

  StreamSubscription<TeamSnapshot>? _snapshotSub;
  StreamSubscription<List<TeamMember>>? _membersSub;
  StreamSubscription<List<JoinRequest>>? _requestsSub;

  /// 화면 닫기 이펙트를 한 번만 보내기 위한 표시.
  bool _closed = false;

  static Stream<E> _sequential<E>(
    Stream<E> events,
    Stream<E> Function(E) mapper,
  ) => events.asyncExpand(mapper);

  static TeamState _initialState(String myUid, TeamSnapshot snapshot) {
    return TeamState(
      myUid: myUid,
      teamId: snapshot.teamId,
      team: snapshot.team,
      myRole: snapshot.myRole,
    );
  }

  Future<void> _onStarted(TeamStarted event, Emitter<TeamState> emit) async {
    final teamId = state.teamId;
    if (teamId == null) {
      _close();
      return;
    }
    await _snapshotSub?.cancel();
    _snapshotSub = _teamData.watchSnapshot().listen(
      (snapshot) => dispatch(TeamSnapshotChanged(snapshot)),
    );
    await _membersSub?.cancel();
    _membersSub = _teams
        .watchMembers(teamId)
        .listen(
          (members) => dispatch(TeamMembersChanged(members)),
          onError: (Object e) => dispatch(TeamStreamFailed(_messageOf(e))),
        );
    await _syncRequestsSubscription();
  }

  Future<void> _onSnapshotChanged(
    TeamSnapshotChanged event,
    Emitter<TeamState> emit,
  ) async {
    final snapshot = event.snapshot;
    if (snapshot.teamId != state.teamId) {
      _close();
      return;
    }
    emit(
      state.copyWith(
        team: snapshot.team,
        myRole: snapshot.myRole,
        clearMyRole: snapshot.myRole == null,
      ),
    );
    await _syncRequestsSubscription();
  }

  /// 팀장·운영진이면 가입 요청을 구독하고, 아니면(위임 등으로 바뀜) 구독을 멈춥니다.
  Future<void> _syncRequestsSubscription() async {
    final teamId = state.teamId;
    if (teamId == null || !state.canManageRequests) {
      await _requestsSub?.cancel();
      _requestsSub = null;
      if (state.requests.isNotEmpty) {
        dispatch(const TeamRequestsChanged([]));
      }
      return;
    }
    _requestsSub ??= _teams
        .watchPendingJoinRequests(teamId)
        .listen(
          (requests) => dispatch(TeamRequestsChanged(requests)),
          onError: (Object e) => dispatch(TeamStreamFailed(_messageOf(e))),
        );
  }

  void _onMembersChanged(TeamMembersChanged event, Emitter<TeamState> emit) {
    emit(
      state.copyWith(
        members: event.members,
        isLoadingMembers: false,
        clearLoadError: true,
      ),
    );
  }

  void _onRequestsChanged(TeamRequestsChanged event, Emitter<TeamState> emit) {
    emit(state.copyWith(requests: event.requests));
  }

  void _onStreamFailed(TeamStreamFailed event, Emitter<TeamState> emit) {
    emit(state.copyWith(isLoadingMembers: false, loadError: event.message));
  }

  Future<void> _onAcceptRequested(
    TeamAcceptRequested event,
    Emitter<TeamState> emit,
  ) async {
    final name = memberNameOf(event.request.displayName);
    await _run(
      emit,
      () => _teams.acceptJoinRequest(request: event.request),
      success: "'$name'님의 가입을 수락했습니다.",
    );
  }

  Future<void> _onRejectRequested(
    TeamRejectRequested event,
    Emitter<TeamState> emit,
  ) async {
    final name = memberNameOf(event.request.displayName);
    await _run(
      emit,
      () => _teams.rejectJoinRequest(
        request: event.request,
        decidedBy: state.myUid,
      ),
      success: "'$name'님의 가입 요청을 거절했습니다.",
    );
  }

  void _onCopyInviteCode(
    TeamCopyInviteCodeRequested event,
    Emitter<TeamState> emit,
  ) {
    final code = state.team?.inviteCode;
    if (code == null || code.isEmpty || !state.canManageInviteCode) return;
    emitEffect(TeamCopyToClipboardEffect(code));
  }

  void _onRenameRequested(TeamRenameRequested event, Emitter<TeamState> emit) {
    if (!state.canEditTeam) return;
    emitEffect(TeamShowRenameDialogEffect(state.team?.name ?? ''));
  }

  Future<void> _onRenameSubmitted(
    TeamRenameSubmitted event,
    Emitter<TeamState> emit,
  ) async {
    if (state.teamId == null || !state.canEditTeam) return;
    final error = TeamNames.validate(event.name);
    if (error != null) {
      emitEffect(TeamShowMessageEffect(error, isError: true));
      return;
    }
    final name = event.name.trim();
    final currentName = state.team?.name ?? '';
    if (name == currentName) return;
    // 대소문자·띄어쓰기만 바꾸면 내 팀이 같은 이름으로 잡히므로 확인하지 않습니다.
    if (TeamNames.keyOf(name) != TeamNames.keyOf(currentName)) {
      emit(state.copyWith(isBusy: true));
      final taken = await _isTeamNameTaken(name);
      emit(state.copyWith(isBusy: false));
      if (taken) {
        emitEffect(TeamConfirmDuplicateRenameEffect(name));
        return;
      }
    }
    await _rename(name, emit);
  }

  /// 안내용 확인이므로 실패하거나 늦으면 이름 변경을 막지 않습니다.
  Future<bool> _isTeamNameTaken(String name) async {
    try {
      return await _teams.isTeamNameTaken(name).timeout(nameCheckTimeout);
    } on Exception catch (e) {
      debugPrint('팀 이름 중복 확인 실패: $e');
      return false;
    }
  }

  Future<void> _rename(String name, Emitter<TeamState> emit) async {
    final teamId = state.teamId;
    // 확인하는 동안 팀이 닫혔거나 역할이 바뀌었을 수 있습니다.
    if (teamId == null || _closed || !state.canEditTeam) return;
    await _run(
      emit,
      () => _teams.renameTeam(teamId: teamId, name: name),
      success: "팀 이름을 '$name'(으)로 바꿨습니다.",
    );
  }

  void _confirm(TeamConfirmAction action, {TeamMember? member}) {
    if (state.isBusy || !_isAllowed(action, member)) return;
    emitEffect(
      TeamConfirmEffect(
        action,
        teamName: state.team?.name ?? '',
        member: member,
      ),
    );
  }

  bool _isAllowed(TeamConfirmAction action, TeamMember? member) {
    return switch (action) {
      TeamConfirmAction.regenerateInviteCode => state.canManageInviteCode,
      TeamConfirmAction.removeMember =>
        member != null && state.canRemove(member),
      TeamConfirmAction.transferOwnership =>
        member != null && state.canTransferTo(member),
      TeamConfirmAction.leaveTeam => state.canLeave,
      TeamConfirmAction.deleteTeam => state.canDeleteTeam,
    };
  }

  Future<void> _onActionConfirmed(
    TeamActionConfirmed event,
    Emitter<TeamState> emit,
  ) async {
    final teamId = state.teamId;
    final member = event.member;
    if (teamId == null || !_isAllowed(event.action, member)) return;

    switch (event.action) {
      case TeamConfirmAction.regenerateInviteCode:
        await _run(
          emit,
          () => _teams.regenerateInviteCode(teamId),
          successOf: (code) => '새 초대 코드 $code 를 발급했습니다. 이전 코드는 더 이상 쓸 수 없습니다.',
        );
      case TeamConfirmAction.removeMember:
        final target = member!;
        await _run(
          emit,
          () => _teams.removeMember(teamId: teamId, uid: target.uid),
          success: "'${memberNameOf(target.displayName)}'님을 팀에서 내보냈습니다.",
        );
      case TeamConfirmAction.transferOwnership:
        final target = member!;
        final myUid = state.myUid;
        await _run(
          emit,
          () => _teams.transferOwnership(
            teamId: teamId,
            fromUid: myUid,
            toUid: target.uid,
          ),
          success: "'${memberNameOf(target.displayName)}'님에게 팀장을 넘겼습니다.",
        );
      case TeamConfirmAction.leaveTeam:
        final myUid = state.myUid;
        final ok = await _run(
          emit,
          () => _teams.removeMember(teamId: teamId, uid: myUid),
        );
        if (ok) _close();
      case TeamConfirmAction.deleteTeam:
        final ok = await _run(emit, () => _teams.deleteTeam(teamId));
        if (ok) _close();
    }
  }

  /// 서버 작업을 실행하고 결과를 안내합니다. 성공하면 `true`.
  Future<bool> _run<T>(
    Emitter<TeamState> emit,
    Future<T> Function() action, {
    String? success,
    String Function(T result)? successOf,
  }) async {
    emit(state.copyWith(isBusy: true));
    try {
      final result = await action();
      final message = successOf?.call(result) ?? success;
      if (message != null) emitEffect(TeamShowMessageEffect(message));
      return true;
    } catch (e) {
      emitEffect(TeamShowMessageEffect(_messageOf(e), isError: true));
      return false;
    } finally {
      if (!isClosed) emit(state.copyWith(isBusy: false));
    }
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    emitEffect(const TeamCloseEffect());
  }

  static String _messageOf(Object error) =>
      error is TeamException ? error.message : '작업을 완료하지 못했습니다 ($error).';

  @override
  Future<void> close() async {
    await _snapshotSub?.cancel();
    await _membersSub?.cancel();
    await _requestsSub?.cancel();
    return super.close();
  }
}
