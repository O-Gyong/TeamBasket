import 'dart:async';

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

  IcfRemoteDataSource? remoteDataSource;
  AuthRepository? authRepository;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    remoteDataSource = FirestoreRemoteDataSource();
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

  final repository = IcfRepositoryImpl(remoteDataSource: remoteDataSource);
  await repository.loadCache();
  unawaited(repository.initialize());

  final mediaStorageRepository = FirebaseMediaStorageRepository();

  runApp(
    IcfApp(
      themeController: themeController,
      repository: repository,
      mediaStorageRepository: mediaStorageRepository,
      authRepository: authRepository,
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
    this.today,
  });

  final ThemeController? themeController;
  final IcfRepository? repository;
  final MediaStorageRepository? mediaStorageRepository;

  /// 소셜 로그인 Repository. `null`이면(Firebase 초기화 실패·테스트) 로그인 게이트 없이 동작합니다.
  final AuthRepository? authRepository;
  final DateTime? today;

  @override
  State<IcfApp> createState() => _IcfAppState();
}

class _IcfAppState extends State<IcfApp> {
  late final ThemeController _themeController;
  late final bool _ownsThemeController;
  late final IcfRepository _repository;
  late final bool _ownsRepository;
  late final MediaStorageRepository _mediaStorageRepository;
  AuthBloc? _authBloc;

  IcfTab _currentTab = IcfTab.dashboard;
  String? _selectedTacticId;

  @override
  void initState() {
    super.initState();
    _ownsThemeController = widget.themeController == null;
    _themeController = widget.themeController ?? ThemeController();
    _ownsRepository = widget.repository == null;
    _repository = widget.repository ?? IcfRepositoryImpl();
    _mediaStorageRepository =
        widget.mediaStorageRepository ?? FirebaseMediaStorageRepository();
    final authRepository = widget.authRepository;
    if (authRepository != null) {
      _authBloc = AuthBloc(repository: authRepository)
        ..dispatch(const AuthStarted());
    }
  }

  @override
  void dispose() {
    if (_ownsThemeController) {
      _themeController.dispose();
    }
    if (_ownsRepository) {
      unawaited(_repository.dispose());
    }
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
        RepositoryProvider<IcfRepository>.value(value: _repository),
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
