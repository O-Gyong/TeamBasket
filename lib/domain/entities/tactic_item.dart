import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/entities/team_data_key.dart';
import 'package:team_basket/domain/entities/media_item.dart';

/// 전술보드 내 퍼센트 좌표 (`0~100`).
class CourtPoint extends Equatable {
  const CourtPoint({required this.x, required this.y});

  final double x;
  final double y;

  static double _parseDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  factory CourtPoint.fromJson(Map<String, dynamic> json) {
    return CourtPoint(x: _parseDouble(json['x']), y: _parseDouble(json['y']));
  }

  Map<String, dynamic> toFirestoreJson() {
    return <String, dynamic>{'x': x, 'y': y};
  }

  @override
  List<Object?> get props => [x, y];
}

/// 전술보드 선수/공 토큰 엔티티 (`[{ id, label, role, type, x, y }]`).
class TacticToken extends Equatable {
  const TacticToken({
    required this.id,
    required this.label,
    required this.role,
    required this.type,
    required this.x,
    required this.y,
  });

  final String id;
  final String label;
  final String role;

  /// `'offense'` | `'defense'` | `'ball'`
  final String type;
  final double x;
  final double y;

  static double _parseDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 50;
  }

  factory TacticToken.fromJson(Map<String, dynamic> json) {
    return TacticToken(
      id: json['id']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      role: json['role']?.toString() ?? '',
      type: json['type']?.toString() ?? 'offense',
      x: _parseDouble(json['x']),
      y: _parseDouble(json['y']),
    );
  }

  Map<String, dynamic> toFirestoreJson() {
    return <String, dynamic>{
      'id': id,
      'label': label,
      'role': role,
      'type': type,
      'x': x,
      'y': y,
    };
  }

  TacticToken copyWith({
    String? id,
    String? label,
    String? role,
    String? type,
    double? x,
    double? y,
  }) {
    return TacticToken(
      id: id ?? this.id,
      label: label ?? this.label,
      role: role ?? this.role,
      type: type ?? this.type,
      x: x ?? this.x,
      y: y ?? this.y,
    );
  }

  @override
  List<Object?> get props => [id, label, role, type, x, y];
}

/// 전술보드 이동 경로/화살표 엔티티 (`[{ points: [{ x, y }], color, tool }]`).
class TacticRoute extends Equatable {
  const TacticRoute({
    required this.points,
    this.color = '#FF6B00',
    this.tool = 'arrow',
  });

  final List<CourtPoint> points;
  final String color;

  /// `'arrow'` | `'line'`
  final String tool;

  factory TacticRoute.fromJson(Map<String, dynamic> json) {
    final rawPoints = json['points'];
    final parsedPoints = <CourtPoint>[];
    if (rawPoints is List) {
      for (final entry in rawPoints) {
        if (entry is Map) {
          parsedPoints.add(
            CourtPoint.fromJson(Map<String, dynamic>.from(entry)),
          );
        }
      }
    } else if (json.containsKey('startX') && json.containsKey('endX')) {
      // 구버전 Firestore 직선 경로 포맷({ startX, startY, endX, endY }) 호환
      parsedPoints.add(
        CourtPoint(
          x: CourtPoint._parseDouble(json['startX']),
          y: CourtPoint._parseDouble(json['startY']),
        ),
      );
      parsedPoints.add(
        CourtPoint(
          x: CourtPoint._parseDouble(json['endX']),
          y: CourtPoint._parseDouble(json['endY']),
        ),
      );
    }
    final rawColor = json['color']?.toString().trim() ?? '';
    final rawTool = json['tool']?.toString().trim() ?? '';
    return TacticRoute(
      points: parsedPoints,
      color: rawColor.isNotEmpty ? rawColor : '#08541c',
      tool: rawTool.isNotEmpty ? rawTool : 'arrow',
    );
  }

  Map<String, dynamic> toFirestoreJson() {
    return <String, dynamic>{
      'points': points.map((p) => p.toFirestoreJson()).toList(growable: false),
      'color': color,
      'tool': tool,
    };
  }

  @override
  List<Object?> get props => [points, color, tool];
}

/// Firestore `teams/{teamId}/tactics` 항목 도메인 엔티티.
class TacticItem extends Equatable implements TeamDataItem {
  const TacticItem({
    required this.id,
    required this.title,
    this.desc = '',
    this.links = const [],
    this.courtView = 'half',
    this.tokens = const [],
    this.routes = const [],
    this.media = const [],
  });

  @override
  final String id;

  @override
  TeamDataKey get dataKey => TeamDataKey.tactics;
  final String title;
  final String desc;
  final List<String> links;

  /// `'half'` | `'full'`
  final String courtView;
  final List<TacticToken> tokens;
  final List<TacticRoute> routes;
  final List<MediaItem> media;

  static List<String> _parseLinks(Map<String, dynamic> json) {
    final rawLinks = json['links'];
    if (rawLinks is List) {
      final list = rawLinks
          .map((e) => e?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList(growable: false);
      if (list.isNotEmpty) return list;
    }
    final legacyLink = json['link']?.toString().trim() ?? '';
    if (legacyLink.isNotEmpty) return [legacyLink];
    return const [];
  }

  factory TacticItem.fromJson(Map<String, dynamic> json) {
    final rawTokens = json['tokens'];
    final parsedTokens = <TacticToken>[];
    if (rawTokens is List) {
      for (final entry in rawTokens) {
        if (entry is Map) {
          parsedTokens.add(
            TacticToken.fromJson(Map<String, dynamic>.from(entry)),
          );
        }
      }
    }

    final rawRoutes = json['routes'];
    final parsedRoutes = <TacticRoute>[];
    if (rawRoutes is List) {
      for (final entry in rawRoutes) {
        if (entry is Map) {
          parsedRoutes.add(
            TacticRoute.fromJson(Map<String, dynamic>.from(entry)),
          );
        }
      }
    }

    final rawView = json['courtView']?.toString().trim();
    return TacticItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      desc: json['desc']?.toString() ?? '',
      links: _parseLinks(json),
      courtView: rawView == 'full' ? 'full' : 'half',
      tokens: parsedTokens,
      routes: parsedRoutes,
      media: MediaItem.listFromJson(json['media']),
    );
  }

  @override
  Map<String, dynamic> toFirestoreJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'desc': desc,
      'links': links,
      'courtView': courtView,
      'tokens': tokens.map((t) => t.toFirestoreJson()).toList(growable: false),
      'routes': routes.map((r) => r.toFirestoreJson()).toList(growable: false),
      'media': MediaItem.sanitizeListForFirestore(media),
    };
  }

  TacticItem copyWith({
    String? id,
    String? title,
    String? desc,
    List<String>? links,
    String? courtView,
    List<TacticToken>? tokens,
    List<TacticRoute>? routes,
    List<MediaItem>? media,
  }) {
    return TacticItem(
      id: id ?? this.id,
      title: title ?? this.title,
      desc: desc ?? this.desc,
      links: links ?? this.links,
      courtView: courtView ?? this.courtView,
      tokens: tokens ?? this.tokens,
      routes: routes ?? this.routes,
      media: media ?? this.media,
    );
  }

  @override
  List<Object?> get props => [
    id,
    title,
    desc,
    links,
    courtView,
    tokens,
    routes,
    media,
  ];
}
