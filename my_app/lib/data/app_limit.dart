/// Per-app daily limit and focus-blocking configuration.
///
/// Stored remotely in Supabase `public.limits` (`(user_id, package_name)` PK)
/// and mirrored locally to native Android storage via MethodChannel `sync`.
class AppLimit {
  const AppLimit({
    required this.packageName,
    required this.limitMinutes,
    this.focusOnly = false,
    this.pendingMinutes,
    this.pendingRemove,
    this.pendingFrom,
  });

  /// Android package name (e.g. `com.instagram.android`).
  final String packageName;

  /// Daily usage cap in minutes. `0` means no daily minute cap (focus-only app).
  final int limitMinutes;

  /// When `true`, this app is also blocked during strict Pomodoro focus phases.
  final bool focusOnly;

  /// Pending raised limit (in minutes) scheduled to apply from [pendingFrom] (M7).
  final int? pendingMinutes;

  /// When `true`, deletion is queued to apply from [pendingFrom] (M7).
  final bool? pendingRemove;

  /// Local date (`yyyy-MM-dd`) when a pending raise or removal takes effect (M7).
  final String? pendingFrom;

  /// Serializes fields into a camelCase map (used by native MethodChannel and tests).
  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'limitMinutes': limitMinutes,
      'focusOnly': focusOnly,
      if (pendingMinutes != null) 'pendingMinutes': pendingMinutes,
      if (pendingRemove != null) 'pendingRemove': pendingRemove,
      if (pendingFrom != null) 'pendingFrom': pendingFrom,
    };
  }

  /// Creates an [AppLimit] from a package name and camelCase field map.
  factory AppLimit.fromMap(String packageName, Map<String, dynamic> map) {
    return AppLimit(
      packageName: packageName,
      limitMinutes: (map['limitMinutes'] as num?)?.toInt() ?? 0,
      focusOnly: (map['focusOnly'] as bool?) ?? false,
      pendingMinutes: (map['pendingMinutes'] as num?)?.toInt(),
      pendingRemove: map['pendingRemove'] as bool?,
      pendingFrom: map['pendingFrom'] as String?,
    );
  }

  /// Serializes this limit as a Supabase `public.limits` Postgres row.
  Map<String, dynamic> toRow(String userId) {
    return <String, dynamic>{
      'user_id': userId,
      'package_name': packageName,
      'limit_minutes': limitMinutes,
      'focus_only': focusOnly,
      'pending_minutes': pendingMinutes,
      'pending_remove': pendingRemove,
      'pending_from': pendingFrom,
    };
  }

  /// Creates an [AppLimit] from a Supabase `public.limits` Postgres row.
  factory AppLimit.fromRow(Map<String, dynamic> row) {
    return AppLimit(
      packageName: (row['package_name'] as String?) ?? '',
      limitMinutes: (row['limit_minutes'] as num?)?.toInt() ?? 0,
      focusOnly: (row['focus_only'] as bool?) ?? false,
      pendingMinutes: (row['pending_minutes'] as num?)?.toInt(),
      pendingRemove: row['pending_remove'] as bool?,
      pendingFrom: row['pending_from'] as String?,
    );
  }

  AppLimit copyWith({
    String? packageName,
    int? limitMinutes,
    bool? focusOnly,
    int? pendingMinutes,
    bool? pendingRemove,
    String? pendingFrom,
  }) {
    return AppLimit(
      packageName: packageName ?? this.packageName,
      limitMinutes: limitMinutes ?? this.limitMinutes,
      focusOnly: focusOnly ?? this.focusOnly,
      pendingMinutes: pendingMinutes ?? this.pendingMinutes,
      pendingRemove: pendingRemove ?? this.pendingRemove,
      pendingFrom: pendingFrom ?? this.pendingFrom,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AppLimit &&
            other.packageName == packageName &&
            other.limitMinutes == limitMinutes &&
            other.focusOnly == focusOnly &&
            other.pendingMinutes == pendingMinutes &&
            other.pendingRemove == pendingRemove &&
            other.pendingFrom == pendingFrom;
  }

  @override
  int get hashCode => Object.hash(
    packageName,
    limitMinutes,
    focusOnly,
    pendingMinutes,
    pendingRemove,
    pendingFrom,
  );

  @override
  String toString() {
    return 'AppLimit(pkg: $packageName, limitMinutes: $limitMinutes, '
        'focusOnly: $focusOnly, pendingMinutes: $pendingMinutes, '
        'pendingRemove: $pendingRemove, pendingFrom: $pendingFrom)';
  }
}
