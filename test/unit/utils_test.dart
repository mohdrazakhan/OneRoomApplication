import 'package:flutter_test/flutter_test.dart';
import 'package:one_room/utils/validators.dart';
import 'package:one_room/utils/formatters.dart';

void main() {
  group('Validators Tests', () {
    test('validateEmail validates valid and invalid emails correctly', () {
      expect(validateEmail('test@example.com'), isNull);
      expect(validateEmail('user.name@domain.co'), isNull);
      expect(validateEmail(''), equals('Email is required'));
      expect(validateEmail(null), equals('Email is required'));
      expect(validateEmail('invalid-email'), equals('Enter a valid email'));
    });

    test('validatePassword validates length constraint', () {
      expect(validatePassword('123456'), isNull);
      expect(validatePassword('password123'), isNull);
      expect(validatePassword('12345'), equals('Password must be at least 6 characters'));
      expect(validatePassword(''), equals('Password is required'));
      expect(validatePassword(null), equals('Password is required'));
    });

    test('validateConfirmPassword checks matching passwords', () {
      expect(validateConfirmPassword('secret123', 'secret123'), isNull);
      expect(validateConfirmPassword('secret123', 'different'), equals('Passwords do not match'));
      expect(validateConfirmPassword('', 'secret123'), equals('Please confirm password'));
      expect(validateConfirmPassword(null, 'secret123'), equals('Please confirm password'));
    });

    test('validateAmount validates positive double numbers', () {
      expect(validateAmount('100'), isNull);
      expect(validateAmount('50.50'), isNull);
      expect(validateAmount('1,500.00'), isNull);
      expect(validateAmount('0'), equals('Amount must be greater than zero'));
      expect(validateAmount('-10'), equals('Amount must be greater than zero'));
      expect(validateAmount('abc'), equals('Enter a valid number'));
      expect(validateAmount(''), equals('Amount is required'));
      expect(validateAmount(null), equals('Amount is required'));
    });

    test('validateDisplayName validates length boundaries', () {
      expect(validateDisplayName('Alice'), isNull);
      expect(validateDisplayName('A'), equals('Name should be at least 2 characters'));
      expect(validateDisplayName(''), equals('Name is required'));
      expect(validateDisplayName(null), equals('Name is required'));
    });
  });

  group('Formatters Tests', () {
    test('formatCurrency formats with default rupee symbol', () {
      final formatted = Formatters.formatCurrency(150.0);
      expect(formatted, contains('150.00'));
      expect(formatted, contains('₹'));
    });

    test('formatRelativeTime returns readable relative string', () {
      final now = DateTime.now();
      expect(Formatters.formatRelativeTime(now), equals('Just now'));
      expect(
        Formatters.formatRelativeTime(now.subtract(const Duration(minutes: 5))),
        equals('5 minutes ago'),
      );
    });
  });
}
