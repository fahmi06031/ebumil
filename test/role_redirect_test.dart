import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/main.dart';

void main() {
  test('setiap peran memiliki route dashboard sendiri', () {
    expect(roleHomeForRole('IBU_HAMIL'), '/app/ibu');
    expect(roleHomeForRole('BIDAN'), '/app/bidan');
    expect(roleHomeForRole('ADMIN'), '/app/admin');
  });

  test('pengguna anonim diarahkan ke login dari route peran', () {
    expect(
      appRedirectFor(
        location: '/app/admin',
        role: null,
        passwordRecoveryPending: false,
      ),
      '/login',
    );
  });

  test('akses route peran lain diarahkan ke dashboard yang sah', () {
    expect(
      appRedirectFor(
        location: '/app/admin',
        role: 'BIDAN',
        passwordRecoveryPending: false,
      ),
      '/app/bidan',
    );
    expect(
      appRedirectFor(
        location: '/app/ibu',
        role: 'ADMIN',
        passwordRecoveryPending: false,
      ),
      '/app/admin',
    );
  });

  test('recovery password mengalahkan redirect dashboard', () {
    expect(
      appRedirectFor(
        location: '/app/admin',
        role: 'ADMIN',
        passwordRecoveryPending: true,
      ),
      '/reset-password',
    );
  });
}
