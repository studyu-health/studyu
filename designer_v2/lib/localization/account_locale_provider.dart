import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_designer_v2/repositories/supabase_client.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

final accountLocaleProvider = Provider<AccountLocaleService>((ref) {
  return AccountLocaleService(ref.watch(supabaseClientProvider).auth);
});
