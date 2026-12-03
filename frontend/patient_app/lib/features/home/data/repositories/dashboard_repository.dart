import '../../../../core/services/api_service.dart';
import '../models/user_summary_model.dart';

class DashboardRepository {
  final ApiService _api;

  const DashboardRepository(this._api);

  /// Calls `GET /api/v1/user/summary` and returns a [UserSummaryModel].
  Future<UserSummaryModel> getUserSummary() async {
    final data = await _api.get('/api/v1/user/summary');
    return UserSummaryModel.fromJson(Map<String, dynamic>.from(data as Map));
  }
}
