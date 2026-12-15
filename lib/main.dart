import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/layout/nav_tab.dart';
import 'package:team_basket/core/layout/responsive_shell.dart';
import 'package:team_basket/core/theme/app_theme.dart';
import 'package:team_basket/core/theme/theme_controller.dart';
import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/auth/auth.dart';
import 'package:team_basket/features/dashboard/dashboard.dart';
import 'package:team_basket/features/more/more.dart';
import 'package:team_basket/features/roster/roster.dart';
import 'package:team_basket/features/rules/rules.dart';
import 'package:team_basket/features/schedule/schedule.dart';
import 'package:team_basket/features/skills/skills.dart';
import 'package:team_basket/features/tactics/tactics.dart';
import 'package:team_basket/firebase_options.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final themeController = ThemeController();
  await themeController.load();

  TeamRemoteDataSource? remoteDataSource;
  AuthRepository? authRepository;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // 오프라인 캐시: 웹도 켜서 읽기 비용을 줄이고 오프라인 쓰기를 보관합니다 (설계 문서 5장).
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
    );
    remoteDataSource = FirestoreTeamDataSource();
    if (AuthConfig.skipAuth && !kReleaseMode) {
      // 개발용: 소셜 로그인 키 설정 전 화면 확인을 위해 로그인 게이트를 건너뜁니다.
      debugPrint('SKIP_AUTH=true — 로그인 게이트를 건너뛰고 홈으로 진입합니다.');
    } else {
      authRepository = FirebaseAuthRepository(
        config: AuthConfig.fromEnvironment(),
      );
    }
  } catch (e) {
    debugPrint('Firebase 초기화 실패 — 로컬 캐시 모드로 동작합니다: $e');
  }

  final repository = TeamDataRepositoryImpl(remoteDataSource: remoteDataSource);
  if (authRepository != null) {
    // 오프라인 우선: 로그인 확인 전에 마지막 팀의 캐시를 먼저 보여 줍니다.
    await repository.restoreLastTeam();
  }

  final mediaStorageRepository = FirebaseMediaStorageRepository(
    teamIdProvider: () => repository.currentTeamId,
  );

  runApp(
    IcfApp(
      themeController: themeController,
      repository: repository,
      mediaStorageRepository: mediaStorageRepository,
      authRepository: authRepository,
      devTeamId: TeamConfig.devTeamId,
    ),
  );
}

class IcfApp extends StatefulWidget {
  const IcfApp({
    super.key,
    this.themeController,
    this.repository,
    this.mediaStorageRepository,
    this.authRepository,
    this.devTeamId = '',
    this.today,
  });

  final ThemeController? themeController;
  final TeamDataRepository? repository;
  final MediaStorageRepository? mediaStorageRepository;

  /// 소셜 로그인 Repository. `null`이면(Firebase 초기화 실패·테스트) 로그인 게이트 없이 동작합니다.
  final AuthRepository? authRepository;

  /// 로그인 후 열 팀 ID (#18 온보딩 전까지 개발용 `DEV_TEAM_ID`).
  /// 비어 있으면 마지막으로 연 팀을 열고, 그것도 없으면 로컬 모드로 동작합니다.
  final String devTeamId;
  final DateTime? today;

  @override
  State<IcfApp> createState() => _IcfAppState();
}

class _IcfAppState extends State<IcfApp> {
  late final ThemeController _themeController;
  late final bool _ownsThemeController;
  late final TeamDataRepository _repository;
  late final bool _ownsRepository;
  late final MediaStorageRepository _mediaStorageRepository;
  AuthBloc? _authBloc;
  StreamSubscription<AuthState>? _authSubscription;

  /// 마지막으로 팀 열기/닫기를 처리한 로그인 사용자 (`null`이면 로그아웃 처리됨).
  String? _sessionUid;
  bool _sessionHandled = false;

  IcfTab _currentTab = IcfTab.dashboard;
  String? _selectedTacticId;

  @override
  void initState() {
    super.initState();
    _ownsThemeController = widget.themeController == null;
    _themeController = widget.themeController ?? ThemeController();
    _ownsRepository = widget.repository == null;
    _repository = widget.repository ?? TeamDataRepositoryImpl();
    _mediaStorageRepository =
        widget.mediaStorageRepository ??
        FirebaseMediaStorageRepository(
          teamIdProvider: () => _repository.currentTeamId,
        );
    final authRepository = widget.authRepository;
    if (authRepository != null) {
      final authBloc = AuthBloc(repository: authRepository)
        ..dispatch(const AuthStarted());
      _authBloc = authBloc;
      _authSubscription = authBloc.stream.listen(_syncTeamWithAuth);
      _syncTeamWithAuth(authBloc.state);
    }
  }

  /// 로그인하면 팀을 열고, 로그아웃하면 팀을 닫고 그 팀의 로컬 캐시를 지웁니다.
  void _syncTeamWithAuth(AuthState auth) {
    if (auth.status == AuthStatus.unknown) return;
    final uid = auth.status == AuthStatus.signedIn ? auth.user?.uid : null;
    if (_sessionHandled && uid == _sessionUid) return;
    _sessionHandled = true;
    _sessionUid = uid;

    if (uid == null) {
      unawaited(_repository.closeTeam(clearCache: true));
      return;
    }
    final teamId = widget.devTeamId.isNotEmpty
        ? widget.devTeamId
        : _repository.currentTeamId;
    if (teamId == null) {
      debugPrint('열 팀이 없습니다 — DEV_TEAM_ID를 지정하세요 (#18 온보딩 전까지). 로컬 모드로 동작합니다.');
      return;
    }
    unawaited(_repository.openTeam(teamId: teamId, uid: uid));
  }

  @override
  void dispose() {
    if (_ownsThemeController) {
      _themeController.dispose();
    }
    if (_ownsRepository) {
      unawaited(_repository.dispose());
    }
    unawaited(_authSubscription?.cancel());
    unawaited(_authBloc?.close());
    super.dispose();
  }

  void _selectTab(IcfTab tab) {
    if (_currentTab == tab && tab != IcfTab.tactics) return;
    setState(() {
      if (tab != IcfTab.tactics) {
        _selectedTacticId = null;
      }
      _currentTab = tab;
    });
  }

  void _openTactic(String tacticId) {
    setState(() {
      _selectedTacticId = tacticId;
      _currentTab = IcfTab.tactics;
    });
  }

  @override
  Widget build(BuildContext context) {
    final authBloc = _authBloc;
    final app = _buildApp(hasAuth: authBloc != null);
    if (authBloc == null) return app;
    return BlocProvider<AuthBloc>.value(
      value: authBloc,
      child: BlocListener<AuthBloc, AuthState>(
        listenWhen: (prev, next) =>
            prev.status != next.status && next.status == AuthStatus.signedOut,
        // 로그아웃 후 다른 계정으로 로그인하면 홈(대시보드)부터 시작하도록 탭 상태를 초기화합니다.
        listener: (_, _) => _selectTab(IcfTab.dashboard),
        child: app,
      ),
    );
  }

  Widget _buildApp({required bool hasAuth}) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<TeamDataRepository>.value(value: _repository),
        RepositoryProvider<MediaStorageRepository>.value(
          value: _mediaStorageRepository,
        ),
      ],
      child: ListenableBuilder(
        listenable: _themeController,
        builder: (context, _) {
          return MaterialApp(
            title: '팀바스켓',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: _themeController.themeMode,
            home: hasAuth
                ? AuthGate(child: _buildShell(hasAuth))
                : _buildShell(hasAuth),
          );
        },
      ),
    );
  }

  Widget _buildShell(bool hasAuth) {
    return ResponsiveShell(
      currentTab: _currentTab,
      onTabSelected: _selectTab,
      isDark: _themeController.isDark,
      onToggleTheme: _themeController.toggle,
      today: widget.today,
      sidebarFooter: hasAuth ? const AccountSidebarFooter() : null,
      child: _buildActiveTab(hasAuth),
    );
  }

  Widget _buildActiveTab(bool hasAuth) {
    return switch (_currentTab) {
      IcfTab.dashboard => DashboardPage(
        onSelectTab: _selectTab,
        onOpenTactic: _openTactic,
        now: widget.today,
      ),
      IcfTab.schedule => SchedulePage(now: widget.today),
      IcfTab.tactics => TacticsPage(initialTacticId: _selectedTacticId),
      IcfTab.skills => const SkillsPage(),
      IcfTab.rules => const RulesPage(),
      IcfTab.roster => const RosterPage(),
      IcfTab.more => MorePage(
        onSelectTab: _selectTab,
        isDark: _themeController.isDark,
        onToggleTheme: _themeController.toggle,
        accountSection: hasAuth ? const AccountMenuCard() : null,
      ),
    };
  }
}
