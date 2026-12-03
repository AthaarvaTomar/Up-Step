import '../../data/app_limit.dart';

/// Formats [dt] as a local `yyyy-MM-dd` date key.
String localDateKey(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Returns tomorrow's local `yyyy-MM-dd` date key relative to [now].
String tomorrowDateKey(DateTime now) {
  final tomorrow = DateTime(now.year, now.month, now.day).add(
    const Duration(days: 1),
  );
  return localDateKey(tomorrow);
}

/// Returns `true` when [proposed] relaxes the daily minute cap compared to
/// [existing] (higher minute cap, or removing the daily cap by setting `0`
/// when a positive cap was active).
bool isLimitRaise(AppLimit existing, AppLimit proposed) {
  if (existing.limitMinutes > 0 && proposed.limitMinutes == 0) {
    return true;
  }
  if (proposed.limitMinutes > existing.limitMinutes) {
    return true;
  }
  return false;
}

/// Applies the M7 raise-tomorrow rule to an edit:
/// - Lowering or tightening applies immediately and clears any pending change.
/// - Raising keeps today's [existing.limitMinutes] active and schedules
///   `pendingMinutes` for tomorrow (`pendingFrom`).
AppLimit applyLimitEditRule(
  AppLimit existing,
  AppLimit proposed, {
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  if (isLimitRaise(existing, proposed)) {
    return AppLimit(
      packageName: existing.packageName,
      limitMinutes: existing.limitMinutes,
      focusOnly: proposed.focusOnly,
      pendingMinutes: proposed.limitMinutes,
      pendingRemove: null,
      pendingFrom: tomorrowDateKey(current),
    );
  }

  return AppLimit(
    packageName: proposed.packageName,
    limitMinutes: proposed.limitMinutes,
    focusOnly: proposed.focusOnly,
  );
}

/// Applies the M7 raise-tomorrow rule to a deletion:
/// keeps the existing limit active today and marks `pendingRemove: true` for
/// tomorrow (`pendingFrom`).
AppLimit applyLimitDeleteRule(AppLimit existing, {DateTime? now}) {
  final current = now ?? DateTime.now();
  return AppLimit(
    packageName: existing.packageName,
    limitMinutes: existing.limitMinutes,
    focusOnly: existing.focusOnly,
    pendingMinutes: null,
    pendingRemove: true,
    pendingFrom: tomorrowDateKey(current),
  );
}

/// Resolves a limit whose `pendingFrom` date is today or earlier.
///
/// Returns `null` if the limit had `pendingRemove == true` and should now be
/// deleted; otherwise returns the updated [AppLimit] with pending fields
/// cleared (or the original [limit] if not yet due).
AppLimit? resolvePendingLimitForDate(AppLimit limit, {DateTime? now}) {
  final pendingFrom = limit.pendingFrom;
  if (pendingFrom == null || pendingFrom.isEmpty) {
    return limit;
  }

  final today = localDateKey(now ?? DateTime.now());
  if (today.compareTo(pendingFrom) < 0) {
    return limit;
  }

  if (limit.pendingRemove == true) {
    return null;
  }

  if (limit.pendingMinutes != null) {
    return AppLimit(
      packageName: limit.packageName,
      limitMinutes: limit.pendingMinutes!,
      focusOnly: limit.focusOnly,
    );
  }

  return AppLimit(
    packageName: limit.packageName,
    limitMinutes: limit.limitMinutes,
    focusOnly: limit.focusOnly,
  );
}
