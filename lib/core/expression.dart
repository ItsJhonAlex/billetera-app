/// Normaliza un importe suelto a notación con punto decimal y sin miles.
///
/// Ejemplos (locale preferente `es`):
/// - `1.234,56` → `1234.56`
/// - `1,234.56` → `1234.56`
/// - `15,50` / `15.50` → `15.50`
/// - `1.234` / `1,234` → `1234` (grupo de miles)
/// - `0,123` / `0.123` → `0.123` (decimal; el `0` evita tratarlo como miles)
///
/// Devuelve `null` si el texto no es un número reconocible.
String? normalizeAmountText(String input) {
  var s = input.trim().replaceAll('\u00A0', '').replaceAll(' ', '');
  if (s.isEmpty) return null;

  var sign = '';
  if (s.startsWith('+') || s.startsWith('-')) {
    sign = s[0] == '-' ? '-' : '';
    s = s.substring(1);
    if (s.isEmpty) return null;
  }

  final lastComma = s.lastIndexOf(',');
  final lastDot = s.lastIndexOf('.');

  if (lastComma >= 0 && lastDot >= 0) {
    // Ambos: el de más a la derecha es el decimal.
    if (lastComma > lastDot) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      s = s.replaceAll(',', '');
    }
  } else if (lastComma >= 0 || lastDot >= 0) {
    final sep = lastComma >= 0 ? ',' : '.';
    final parts = s.split(sep);
    if (parts.length == 2) {
      final before = parts[0];
      final after = parts[1];
      // 1.234 / 1,234 → miles si la parte entera no es solo "0".
      if (after.length == 3 && before.isNotEmpty && before != '0') {
        s = '$before$after';
      } else {
        s = '$before.$after';
      }
    } else if (parts.length > 2) {
      // 1.234.567 → solo miles.
      if (parts.skip(1).every((p) => p.length == 3)) {
        s = parts.join();
      } else {
        return null;
      }
    } else {
      return null;
    }
  }

  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(s)) return null;
  return '$sign$s';
}

/// Evaluador de expresiones aritméticas simples para los campos de importe.
///
/// Soporta `+`, `-`, `*`, `/`, paréntesis y precedencia estándar
/// (`*` y `/` antes que `+` y `-`). Acepta coma o punto decimal y separadores
/// de miles en cada número. Devuelve `null` ante cualquier entrada inválida
/// (texto suelto, paréntesis desbalanceados, división por cero, etc.).
///
/// Es un parser de descenso recursivo: pura lógica, sin estado global, fácil
/// de testear. NO usa `eval` ni nada que ejecute código arbitrario.
///
/// Gramática:
///   expr   := term (('+' | '-') term)*
///   term   := factor (('*' | '/') factor)*
///   factor := number | '(' expr ')' | ('+' | '-') factor
double? evaluateExpression(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return null;
  try {
    final parser = _Parser(trimmed);
    final value = parser.parseExpression();
    parser.expectEnd();
    if (value.isNaN || value.isInfinite) return null;
    return value;
  } on _ParseError {
    return null;
  }
}

class _ParseError implements Exception {}

class _Parser {
  _Parser(this._src);

  final String _src;
  int _pos = 0;

  void _skipSpaces() {
    while (_pos < _src.length && _src[_pos] == ' ') {
      _pos++;
    }
  }

  bool get _atEnd {
    _skipSpaces();
    return _pos >= _src.length;
  }

  String get _current => _src[_pos];

  void expectEnd() {
    if (!_atEnd) throw _ParseError();
  }

  double parseExpression() {
    var value = _parseTerm();
    while (!_atEnd && (_current == '+' || _current == '-')) {
      final op = _current;
      _pos++;
      final rhs = _parseTerm();
      value = op == '+' ? value + rhs : value - rhs;
    }
    return value;
  }

  double _parseTerm() {
    var value = _parseFactor();
    while (!_atEnd && (_current == '*' || _current == '/')) {
      final op = _current;
      _pos++;
      final rhs = _parseFactor();
      if (op == '*') {
        value = value * rhs;
      } else {
        if (rhs == 0) throw _ParseError(); // división por cero
        value = value / rhs;
      }
    }
    return value;
  }

  double _parseFactor() {
    if (_atEnd) throw _ParseError();
    final c = _current;
    if (c == '+') {
      _pos++;
      return _parseFactor();
    }
    if (c == '-') {
      _pos++;
      return -_parseFactor();
    }
    if (c == '(') {
      _pos++;
      final value = parseExpression();
      _skipSpaces();
      if (_atEnd || _current != ')') throw _ParseError();
      _pos++; // consume ')'
      return value;
    }
    return _parseNumber();
  }

  double _parseNumber() {
    _skipSpaces();
    final start = _pos;
    while (_pos < _src.length) {
      final ch = _src[_pos];
      final isDigit = ch.codeUnitAt(0) >= 0x30 && ch.codeUnitAt(0) <= 0x39;
      if (isDigit || ch == '.' || ch == ',') {
        _pos++;
      } else {
        break;
      }
    }
    if (_pos == start) throw _ParseError();
    final text = _src.substring(start, _pos);
    final normalized = normalizeAmountText(text);
    if (normalized == null) throw _ParseError();
    final value = double.tryParse(normalized);
    if (value == null) throw _ParseError();
    return value;
  }
}
