import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/consent_model.dart';
import '../../data/repositories/consent_repository.dart';

final consentsProvider = FutureProvider<List<ConsentModel>>((ref) {
  return ref.read(consentRepositoryProvider).fetchMyConsents();
});
