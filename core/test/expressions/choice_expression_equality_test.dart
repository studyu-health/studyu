import 'package:studyu_core/core.dart';
import 'package:test/test.dart';

ChoiceExpression _expression(String target, Set<dynamic> choices) =>
    ChoiceExpression()
      ..target = target
      ..choices = choices;

void main() {
  test('choice expressions are equal only for the same target and choices', () {
    final expression = _expression('question', {'a', 'b'});

    expect(expression, _expression('question', {'b', 'a'}));
    expect(expression.hashCode, _expression('question', {'b', 'a'}).hashCode);
    expect(expression, isNot(_expression('question', {'a'})));
    expect(expression, isNot(_expression('other', {'a', 'b'})));
  });
}
