import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Rational', () {
    test('equals another that names the same number', () {
      expect(const Rational(2520, 64), const Rational(315, 8));
      expect(
        const Rational(2520, 64).hashCode,
        const Rational(315, 8).hashCode,
      );
      expect(const Rational(1, 3), isNot(const Rational(1, 2)));
    });

    test('parses a decimal exactly', () {
      expect(Rational.tryParse('17.32'), const Rational(433, 25));
      expect(Rational.tryParse('0.1'), const Rational(1, 10));
      expect(Rational.tryParse('-3'), const Rational(-3));
      expect(Rational.tryParse('.5'), const Rational(1, 2));
      expect(Rational.tryParse('7.'), const Rational(7));
    });

    test('refuses what is not a decimal, or is too long to keep', () {
      expect(Rational.tryParse(''), isNull);
      expect(Rational.tryParse('.'), isNull);
      expect(Rational.tryParse('1e5'), isNull);
      expect(Rational.tryParse('1/2'), isNull);
      expect(Rational.tryParse('10000000000000000'), isNull);
      expect(Rational.tryParse('1.0000000000000000001'), isNull);
      expect(Rational.tryParse('12345678901234567'), isNull);
      expect(Rational.tryParse('1234567890.1234567'), isNull);
    });

    test('keeps a decimal of exactly 2⁵³ and refuses one more', () {
      const limit = Rational.maxMagnitude;
      expect(Rational.tryParse('$limit'), const Rational(limit));
      expect(
        Rational.tryParse('${limit ~/ 100}.92'),
        const Rational(limit, 100),
      );
      expect(Rational.tryParse('${limit + 1}'), isNull);
    });

    test('adds, subtracts, multiplies and divides exactly', () {
      const tenth = Rational(1, 10);
      var sum = Rational.zero;
      for (var i = 0; i < 1000; i++) {
        sum += tenth;
      }
      expect(sum, const Rational(100));
      expect(const Rational(1, 3) * const Rational(3), const Rational(1));
      expect(const Rational(5, 2) - const Rational(1, 2), const Rational(2));
      expect(const Rational(1) / const Rational(-4), const Rational(-1, 4));
      expect(-const Rational(1, 4), const Rational(-1, 4));
    });

    test('rounds a half toward +∞ and floors toward −∞', () {
      expect(const Rational(5, 2).round(), 3);
      expect(const Rational(-5, 2).round(), -2);
      expect(const Rational(7, 3).round(), 2);
      expect(const Rational(-7, 3).floor(), -3);
      expect(const Rational(7, 3).floor(), 2);
    });

    test('compares, tells a whole number and zero, and converts', () {
      expect(const Rational(1, 3).compareTo(const Rational(1, 2)), lessThan(0));
      expect(const Rational(6, 3).isWhole, isTrue);
      expect(const Rational(7, 3).isWhole, isFalse);
      expect(Rational.zero.isZero, isTrue);
      expect(const Rational(1, 4).toDouble(), 0.25);
      expect('${const Rational(6, 4).reduced}', '3/2');
      expect('${const Rational(6, 3).reduced}', '2');
    });

    test('a result past 2⁵³ is an overflow, not a wrong number', () {
      const huge = Rational(Rational.maxMagnitude);
      expect(() => huge * const Rational(2), throwsA(isA<RationalOverflow>()));
      expect(
        () => const Rational(1, Rational.maxMagnitude) / const Rational(2),
        throwsA(isA<RationalOverflow>()),
      );
    });

    test('a result of exactly 2⁵³ is kept and one more is an overflow', () {
      const limit = Rational.maxMagnitude;
      expect(
        const Rational(limit - 1) + const Rational(1),
        const Rational(limit),
      );
      expect(
        const Rational(1, limit ~/ 2) / const Rational(2),
        const Rational(1, limit),
      );
      expect(
        () => const Rational(limit) + const Rational(1),
        throwsA(isA<RationalOverflow>()),
      );
      expect(
        () => const Rational(1, limit + 1) * const Rational(1),
        throwsA(isA<RationalOverflow>()),
      );
    });

    test('a product that would wrap a 64-bit int is an overflow too', () {
      const twoToThe32 = Rational(1 << 32);
      const tiny = Rational(1, 1 << 32);
      expect(() => twoToThe32 * twoToThe32, throwsA(isA<RationalOverflow>()));
      expect(() => twoToThe32 + tiny, throwsA(isA<RationalOverflow>()));
      expect(
        () => tiny - const Rational(1, (1 << 33) + 1),
        throwsA(isA<RationalOverflow>()),
      );
      expect(() => tiny / twoToThe32, throwsA(isA<RationalOverflow>()));
      expect(
        () => twoToThe32.compareTo(tiny),
        throwsA(isA<RationalOverflow>()),
      );
    });

    test('a product just under 2⁶¹ on the way to a sum is kept', () {
      const twoToThe45 = Rational(1 << 53, 1 << 8);
      const justUnder = Rational((1 << 45) * 255 - 1, 255);
      expect(twoToThe45 - justUnder, const Rational(1, 255));
    });

    test('a product of exactly 2⁶¹ on the way to a difference is kept', () {
      const left = Rational(1 << 53, 257);
      const right = Rational(((1 << 61) + 32) ~/ 257 - 1, 1 << 8);
      expect(left - right, const Rational(225, 257 << 8));
    });

    test('a product or a quotient divides out what its two sides share '
        'first, so one that fits never overflows', () {
      const fifteenDigits = Rational(500000000000001, 100000000000000);
      const inchesPerMetre = Rational(5000, 127);
      const metres = Rational(500000000000001, 2540000000000);
      expect(fifteenDigits * inchesPerMetre, metres);
      expect(inchesPerMetre * fifteenDigits, metres);
      expect(metres / inchesPerMetre, fifteenDigits);
      expect(-metres / inchesPerMetre, -fifteenDigits);
      expect(metres / -inchesPerMetre, -fifteenDigits);
    });

    test('a product of 2⁶², which would wrap when added, is refused', () {
      const overOneLess = Rational(1 << 31, (1 << 31) - 1);
      const one = Rational(1 << 31, 1 << 31);
      expect(() => overOneLess + one, throwsA(isA<RationalOverflow>()));
    });

    test('a sum is formed over the shared denominator, so two decimals of '
        'fourteen places add on 10¹⁴ and not on 10²⁸', () {
      const tenToThe14 = 100000000000000;
      expect(
        const Rational(999999999999999, tenToThe14) -
            const Rational(999999999999998, tenToThe14),
        const Rational(1, tenToThe14),
      );
      expect(
        const Rational(999999999999999, tenToThe14) +
            const Rational(1, tenToThe14),
        const Rational(10),
      );
      expect(
        const Rational(1 << 31, 1 << 31) + const Rational(1 << 31, 1 << 31),
        const Rational(2),
      );
      expect(
        const Rational(1, 6) + const Rational(1, 4),
        const Rational(5, 12),
        reason:
            'denominators that share a factor meet on their least '
            'common multiple',
      );
    });

    test('dividing by zero is an ArgumentError', () {
      expect(() => const Rational(1) / Rational.zero, throwsArgumentError);
    });
  });
}
