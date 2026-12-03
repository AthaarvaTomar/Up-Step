import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/app_limit.dart';
import '../../data/auth_providers.dart';
import 'limits_providers.dart';

final limitsStreamProvider = StreamProvider<List<AppLimit>>((ref) async* {
  final uid = await ref.watch(authUidProvider.future);
  final repo = ref.watch(limitsRepositoryProvider);
  yield* repo.watchLimits(uid);
});
