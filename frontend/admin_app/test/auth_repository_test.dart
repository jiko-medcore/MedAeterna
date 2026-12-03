import 'package:admin_app/core/network/api_client.dart';
import 'package:admin_app/core/storage/secure_storage_service.dart';
import 'package:admin_app/features/auth/data/auth_repository.dart';
import 'package:admin_app/features/auth/data/models/auth_models.dart';
import 'package:admin_app/features/dashboard/data/practitioner_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AuthRepository.login sends form-urlencoded username and password', () async {
    RequestOptions? capturedOptions;

    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          capturedOptions = options;
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {'access_token': 'admin_jwt_123'},
            ),
          );
        },
      ),
    );

    final repo = AuthRepository(
      ApiClient(dio),
      SecureStorageService(const FlutterSecureStorage()),
    );

    final token = await repo.login(
      const LoginRequest(email: 'admin@medcore.com', password: 'secret'),
    );

    expect(token, 'admin_jwt_123');
    expect(capturedOptions, isNotNull);
    expect(capturedOptions!.path, '/auth/login');
    expect(
      capturedOptions!.contentType,
      Headers.formUrlEncodedContentType,
    );
    expect(capturedOptions!.data, {
      'username': 'admin@medcore.com',
      'password': 'secret',
    });
  });

  test('UserMe and SignupResponse handle nullable role and backend signup shape', () {
    final user = UserMe.fromJson({
      'id': 'u1',
      'email': 'doctor@medaeterna.com',
      'role': null,
    });
    expect(user.role, isNull);

    final signup = SignupResponse.fromJson({
      'status': 'pending_verification',
      'message': 'Check email',
      'user_id': 'u1',
    });
    expect(signup.status, 'pending_verification');
    expect(signup.userId, 'u1');
  });

  test('PractitionerProfile parses specialties cleanly', () {
    final profile = PractitionerProfile.fromJson({
      'id': 'doc_1',
      'first_name': 'Jane',
      'last_name': 'Smith',
      'specialties': [
        {'text': 'Cardiology'},
      ],
    });
    expect(profile.displayName, 'Dr. Jane Smith');
    expect(profile.primarySpecialty, 'Cardiology');
  });
}
