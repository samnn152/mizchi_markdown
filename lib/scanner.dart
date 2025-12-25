import 'dart:math' as math;

class Scanner {
  final String source;
  final List<int> chars;
  int position;
  final int length;
  final List<int>? utf16Offset;

  Scanner._(this.source, this.chars, this.position, this.length, this.utf16Offset);

  factory Scanner(String source) {
    final chars = source.runes.toList();
    final len = chars.length;

    final hasNonBmp = source.length != len;

    List<int>? utf16Offsets;

    if (hasNonBmp) {
      final offsets = List<int>.filled(len + 1, 0);
      int utf16Pos = 0;

      for (int i = 0; i < len; i++) {
        offsets[i] = utf16Pos;
        if (_isNonBmp(chars[i])) {
          utf16Pos += 2;
        } else {
          utf16Pos += 1;
        }
      }

      offsets[len] = utf16Pos;
      utf16Offsets = offsets;
    }

    return Scanner._(source, chars, 0, len, utf16Offsets);
  }

  // --------------------
  // Helpers
  // --------------------

  static bool _isNonBmp(int codePoint) => codePoint > 0xFFFF;

  bool get isEof => position >= length;

  int toUtf16Index(int cpIndex) {
    return utf16Offset?[cpIndex] ?? cpIndex;
  }

  String? get peek => isEof ? null : String.fromCharCode(chars[position]);

  String? peekAt(int offset) {
    final idx = position + offset;

    if (idx >= length || idx < 0) return null;
    return String.fromCharCode(chars[idx]);
  }

  void advance(int n) {
    position = math.min(position + n, length);
  }

  String? consume() => isEof ? null : String.fromCharCode(chars[position++]);

  String get remaining {
    if (isEof) return "";
    final utf16Start = toUtf16Index(position);
    final utf16End = toUtf16Index(length);
    return source.substring(utf16Start, utf16End);
  }

  String substring(int start, int end) {
    int clampedStart = start.clamp(0, length);
    int clampedEnd = end.clamp(0, length);

    if (clampedStart >= clampedEnd) return "";

    final utf16Start = toUtf16Index(clampedStart);
    final utf16End = toUtf16Index(clampedEnd);

    return source.substring(utf16Start, utf16End);
  }

  int skipSpaces() {
    final start = position;

    while (!isEof) {
      final c = String.fromCharCode(chars[position]);
      if (c == ' ' || c == '\t') {
        position++;
      } else {
        break;
      }
    }

    return position - start;
  }

  int countLeadingSpaces() {
    int count = 0;
    int index = position;

    while (index < length) {
      final c = String.fromCharCode(chars[index]);

      if (c == ' ') {
        count++;
        index++;
      } else if (c == '\t') {
        count = (count ~/ 4 + 1) * 4;
        index++;
      } else {
        break;
      }
    }

    return count;
  }

  String readLine() {
    final start = position;
    while (!isEof) {
      if (String.fromCharCode(chars[position]) == '\n') break;
      position += 1;
    }

    return source.substring(toUtf16Index(start), toUtf16Index(position));
  }

  void skipLine() {
    while (!isEof) {
      final c = String.fromCharCode(chars[position]);
      position++;
      if (c == '\n') break;
    }
  }

  bool isBlankLine() {
    int index = position;
    while (index < length) {
      final c = String.fromCharCode(chars[index]);
      if (c == "\n") return true;
      if (c != ' ' && c != '\t') return false;
      index++;
    }
    return true;
  }

  bool matches(String s) {
    final runes = s.runes;
    final slen = runes.length;

    if (position + slen > length) {
      return false;
    }

    int i = 0;
    for (final c in runes) {
      if (chars[position + i] != c) {
        return false;
      }
      i++;
    }

    return true;
  }

  bool consumeString(String s) {
    if (matches(s)) {
      position += s.length;
      return true;
    }
    return false;
  }

  int countChar(String c) {
    int count = 0;
    int index = position;

    while (index < length) {
      if (String.fromCharCode(chars[index]) == c) {
        count++;
        index++;
      } else {
        break;
      }
    }

    return count;
  }

  int save() {
    return position;
  }

  void restore(int position) {
    this.position = position;
  }
}
