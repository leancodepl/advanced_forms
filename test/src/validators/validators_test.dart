import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

const error = 'error';

void main() {
  group('dynamicValidator', () {
    test('runs the validator returned by the builder', () {
      final validator = dynamicValidator<String?, String>(() => filled(error));

      expect(validator(''), error);
      expect(validator('a'), isNull);
    });

    test('accepts everything when the builder returns null', () {
      final validator = dynamicValidator<String?, String>(() => null);

      expect(validator(''), isNull);
    });
  });

  group('conditionalValidator', () {
    test('runs the validator while enabled', () {
      final validator = conditionalValidator(filled(error), () => true);

      expect(validator(''), error);
      expect(validator('a'), isNull);
    });

    test('accepts everything while disabled', () {
      final validator = conditionalValidator(filled(error), () => false);

      expect(validator(''), isNull);
    });
  });

  group('boundedNonNegativeInteger', () {
    final validator = boundedNonNegativeInteger(10, error);

    test('accepts numbers from 0 to the bound, inclusive', () {
      expect(validator('0'), isNull);
      expect(validator('7'), isNull);
      expect(validator('10'), isNull);
    });

    test('accepts the ">bound" form', () {
      expect(validator('>10'), isNull);
    });

    test('rejects numbers above the bound, malformed input and null', () {
      expect(validator('11'), error);
      expect(validator('-1'), error);
      expect(validator('07'), error);
      expect(validator('>9'), error);
      expect(validator('abc'), error);
      expect(validator(null), error);
    });
  });

  group('positiveInteger', () {
    final validator = positiveInteger(error);

    test('accepts integers above 0', () {
      expect(validator('1'), isNull);
      expect(validator('42'), isNull);
    });

    test('rejects 0, negatives, non-integers and null', () {
      expect(validator('0'), error);
      expect(validator('-3'), error);
      expect(validator('1.5'), error);
      expect(validator('abc'), error);
      expect(validator(null), error);
    });
  });

  group('nonNegativeInteger', () {
    final validator = nonNegativeInteger(error);

    test('accepts 0 and positive integers', () {
      expect(validator('0'), isNull);
      expect(validator('3'), isNull);
    });

    test('rejects negatives, non-integers and null', () {
      expect(validator('-1'), error);
      expect(validator('abc'), error);
      expect(validator(null), error);
    });
  });

  group('positiveDecimal', () {
    final validator = positiveDecimal(error);

    test('accepts decimals above 0', () {
      expect(validator('0.5'), isNull);
      expect(validator('2'), isNull);
    });

    test('rejects 0, negatives, non-numbers and null', () {
      expect(validator('0'), error);
      expect(validator('-0.5'), error);
      expect(validator('abc'), error);
      expect(validator(null), error);
    });
  });

  group('nonNegativeDecimal', () {
    final validator = nonNegativeDecimal(error);

    test('accepts 0 and positive decimals', () {
      expect(validator('0'), isNull);
      expect(validator('0.5'), isNull);
      expect(validator('2.5'), isNull);
    });

    test('rejects negatives, non-numbers and null', () {
      expect(validator('-0.5'), error);
      expect(validator('abc'), error);
      expect(validator(null), error);
    });
  });

  group('or', () {
    test('accepts when any validator accepts', () {
      final validator = or([exactly('a', 'not a'), exactly('b', 'not b')]);

      expect(validator('b'), isNull);
    });

    test('returns the first error when none accept', () {
      final validator = or([exactly('a', 'not a'), exactly('b', 'not b')]);

      expect(validator('c'), 'not a');
    });

    test('returns the shared message when none accept', () {
      final validator =
          or([exactly('a', 'not a'), exactly('b', 'not b')], 'shared');

      expect(validator('c'), 'shared');
    });
  });

  group('and', () {
    test('returns the first error', () {
      final validator = and([filled('empty'), notLongerThan(2, 'too long')]);

      expect(validator('abc'), 'too long');
      expect(validator(''), 'empty');
      expect(validator('ab'), isNull);
    });

    test('returns the shared message instead of the first error', () {
      final validator =
          and([filled('empty'), notLongerThan(2, 'too long')], 'shared');

      expect(validator('abc'), 'shared');
    });
  });

  group('exactly', () {
    test('accepts only the given string', () {
      final validator = exactly('yes', error);

      expect(validator('yes'), isNull);
      expect(validator('no'), error);
      expect(validator(null), error);
    });
  });

  group('filled', () {
    final validator = filled(error);

    test('accepts non-blank strings', () {
      expect(validator('a'), isNull);
      expect(validator(' a '), isNull);
    });

    test('rejects null, empty and whitespace-only strings', () {
      expect(validator(null), error);
      expect(validator(''), error);
      expect(validator('   '), error);
    });
  });

  group('notLongerThan', () {
    final validator = notLongerThan(3, error);

    test('accepts strings up to the max length and null', () {
      expect(validator('abc'), isNull);
      expect(validator(''), isNull);
      expect(validator(null), isNull);
    });

    test('rejects longer strings', () {
      expect(validator('abcd'), error);
    });
  });

  group('atLeastLength', () {
    final validator = atLeastLength(3, error);

    test('accepts strings of at least the min length', () {
      expect(validator('abc'), isNull);
      expect(validator('abcd'), isNull);
    });

    test('rejects shorter strings and null', () {
      expect(validator('ab'), error);
      expect(validator(null), error);
    });
  });

  group('mustBeTrue', () {
    final validator = mustBeTrue(error);

    test('accepts only true', () {
      expect(validator(true), isNull);
      expect(validator(false), error);
      expect(validator(null), error);
    });
  });

  group('notEmpty', () {
    final validator = notEmpty<int, String>(error);

    test('accepts non-empty lists', () {
      expect(validator([1]), isNull);
    });

    test('rejects empty lists and null', () {
      expect(validator([]), error);
      expect(validator(null), error);
    });
  });

  group('nothing', () {
    final validator = nothing(error);

    test('accepts empty strings and null', () {
      expect(validator(''), isNull);
      expect(validator(null), isNull);
    });

    test('rejects non-empty strings', () {
      expect(validator('a'), error);
    });
  });

  group('ValidatorCombinators', () {
    final isA = exactly('a', 'not a');
    final short = notLongerThan(1, 'too long');

    test('& returns the first error, then the second', () {
      final validator = isA & short;

      expect(validator('b'), 'not a');
      expect(validator('a'), isNull);
      expect((short & isA)('b'), 'not a');
      expect((short & isA)('bb'), 'too long');
    });

    test('| accepts when either accepts', () {
      expect((isA | short)('a'), isNull);
      expect((isA | short)('b'), isNull);
    });

    test('| returns the first error when both reject', () {
      expect((isA | short)('bb'), 'not a');
    });
  });
}
