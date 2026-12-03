import 'package:flutter_test/flutter_test.dart';
import 'package:medcore/features/auth/presentation/providers/auth_provider.dart';

void main() {
  test('AuthState defaults to unknown and unauthenticated helper', () {
    const state = AuthState();
    expect(state.status, AuthStatus.unknown);
    expect(state.isAuthenticated, isFalse);

    final authed = state.copyWith(
      status: AuthStatus.authenticated,
      token: 'jwt_token',
      userId: 'user_1',
      email: 'patient@medcore.com',
    );
    expect(authed.isAuthenticated, isTrue);
    expect(authed.token, 'jwt_token');
    expect(authed.userId, 'user_1');
    expect(authed.email, 'patient@medcore.com');
  });
}
