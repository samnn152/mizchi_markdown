part of 'parser.dart';

bool _containsLink(List<Inline> inlines) {
  for (final inline in inlines) {
    switch (inline) {
      case Link() || RefLink():
        return true;
      case Emphasis(children: final children) ||
          Strong(children: final children) ||
          Strikethrough(children: final children):
        if (_containsLink(children)) {
          return true;
        }
      default:
    }
  }

  return false;
}

void _trimTrailingSpaceFromLastText(List<Inline> inlines) {
  if (inlines.isEmpty) return;

  final last = inlines.last;
  if (last is! Text) return;

  final content = last.content;
  final len = content.length;
  if (len == 0 || content.codeUnitAt(len - 1) != ' '.codeUnitAt(0)) return;

  // Tìm vị trí ký tự cuối cùng không phải space
  var end = len - 1;
  while (end > 0 && content.codeUnitAt(end - 1) == ' '.codeUnitAt(0)) {
    end -= 1;
  }

  // Thay thế inline cuối cùng
  inlines.removeLast();
  if (end > 0) {
    inlines.add(Text(content: content.substring(0, end), span: last.span));
  }
}

List<Inline> parseInlines(String text, [bool strict = false]) {
  if (strict) {
    return _parseInlinesWithDelimiterStack(text);
  } else {
    return _parseInlinesFast(text);
  }
}

List<Inline> _parseInlinesFast(String text) {
  final scanner = Scanner(text);
  final parser = _InlineParser(scanner);
  return parser.parse();
}

class _InlineParser {
  final Scanner scanner;

  const _InlineParser(this.scanner);

  List<Inline> parse() {
    final inlines = <Inline>[];

    while (!scanner.isEof) {
      final inline = parseInline();
      if (inline != null) {
        // Trim trailing spaces before soft/hard breaks
        if (inline is SoftBreak || inline is HardBreak) {
          _trimTrailingSpaceFromLastText(inlines);
        }
        inlines.add(inline);
      } else {
        // Fallback: consume single character as text
        final start = scanner.position;
        final c = scanner.consume();
        if (c == null) break;

        final text = c;
        if (inlines.isNotEmpty && inlines.last is Text) {
          final last = inlines.removeLast() as Text;
          inlines.add(Text(content: last.content + text, span: Span(last.span.from, scanner.position)));
        } else {
          inlines.add(Text(content: text, span: Span(start, scanner.position)));
        }
      }
    }

    return inlines;
  }

  Inline? parseInline() {
    final start = scanner.position;
    final c = scanner.peek;

    switch (c) {
      case '\\':
        return tryParseEscape(start);

      case '`':
        return tryParseCodeSpan(start);

      case '*':
        return tryParseEmphasis(start, '*');

      case '_':
        return tryParseEmphasis(start, '_');

      case '~':
        return tryParseStrikethrough(start);

      case '[':
        // Check for footnote reference [^label]
        final next = scanner.peekAt(1);
        if (next == '^') {
          final fnRef = tryParseFootnoteReference(start);
          if (fnRef != null) return fnRef;
        }
        return tryParseLink(start);

      case '!':
        return tryParseImage(start);

      case '<':
        return tryParseAutolink(start);

      case ' ':
        return tryParseHardBreak(start);

      case '\n':
        scanner.advance(1);
        // Skip leading spaces after newline
        while (scanner.peek == ' ') {
          scanner.advance(1);
        }
        return SoftBreak(span: Span(start, scanner.position));

      default:
        return null;
    }
  }

  Inline tryParseEscape(int start) {
    scanner.advance(1); // Skip backslash

    final c = scanner.peek;
    if (c == '\n') {
      // Backslash + newline = hard break
      scanner.advance(1);
      // Skip leading spaces after newline
      while (scanner.peek == ' ') {
        scanner.advance(1);
      }
      return HardBreak(style: HardBreakStyle.backslash, span: Span(start, scanner.position));
    } else if (c != null && _isPunctuation(c)) {
      // Escaped punctuation becomes literal text
      scanner.advance(1);
      return Text(content: c, span: Span(start, scanner.position));
    } else {
      // Not a valid escape, return backslash as text
      return Text(content: "\\", span: Span(start, scanner.position));
    }
  }

  Inline? tryParseCodeSpan(int start) {
    // Count opening backticks
    final backtickCount = scanner.countChar('`');
    if (backtickCount == 0) return null;
    scanner.advance(backtickCount);

    final contentBuffer = StringBuffer();

    while (!scanner.isEof) {
      final closingCount = scanner.countChar('`');
      if (closingCount == backtickCount) {
        // Found matching closing backticks
        final content = contentBuffer.toString();
        scanner.advance(closingCount);

        // Trim single leading/trailing space if present, but not if content is all spaces
        String trimmed;
        if (content.length >= 2 && content.startsWith(' ') && content.endsWith(' ') && content.trim().isNotEmpty) {
          trimmed = content.substring(1, content.length - 1);
        } else {
          trimmed = content;
        }

        return Code(content: trimmed, backtickCount: backtickCount, span: Span(start, scanner.position));
      } else if (closingCount > 0) {
        // Wrong number of backticks, include them in content
        contentBuffer.write('`' * closingCount);
        scanner.advance(closingCount);
      } else {
        final c = scanner.consume();
        if (c == null) break;
        contentBuffer.write(c);
      }
    }

    // No closing backticks found, restore position
    scanner.restore(start);
    return null;
  }

  Inline? tryParseEmphasis(int start, String markerChar) {
    // Count opening markers
    final markerCount = scanner.countChar(markerChar);
    if (markerCount == 0) return null;

    // Handle 1, 2, or 3+ markers.
    // If 3 or more markers, treat as nested strong+emphasis (consume 3).
    final bool nestedStrongEm = markerCount >= 3;
    final isStrong = !nestedStrongEm && markerCount >= 2;
    final consumeCount = nestedStrongEm ? 3 : (isStrong ? 2 : 1);
    scanner.advance(consumeCount);

    // Check if followed by whitespace (not valid opener)
    final next = scanner.peek;
    if (next == null || next == ' ' || next == '\t' || next == '\n') {
      scanner.restore(start);
      return null;
    }

    // Parse content until closing marker
    final (children, closed) = _parseUntilClosingMarker(markerChar, consumeCount);
    if (children.isEmpty) {
      scanner.restore(start);
      return null;
    }

    final marker = markerChar == '*' ? EmphasisMarker.asterisk : EmphasisMarker.underscore;

    if (nestedStrongEm) {
      // Create nested Strong(Emphasis(...))
      final inner = Emphasis(marker: marker, children: children, closed: closed, span: Span(start + 1, scanner.position - 1));
      return Strong(marker: marker, children: [inner], closed: closed, span: Span(start, scanner.position));
    }

    if (isStrong) {
      return Strong(children: children, marker: marker, closed: closed, span: Span(start, scanner.position));
    } else {
      return Emphasis(children: children, marker: marker, closed: closed, span: Span(start, scanner.position));
    }
  }

  (List<Inline>, bool) _parseUntilClosingMarker(String markerChar, int markerCount) {
    final children = <Inline>[];
    final textBuffer = StringBuffer();
    final textStart = scanner.position;

    while (!scanner.isEof) {
      // Check for closing marker
      final closingCount = scanner.countChar(markerChar);
      if (closingCount >= markerCount) {
        final prevChar = scanner.peekAt(-1);
        if (prevChar != null && prevChar != ' ' && prevChar != '\t' && prevChar != '\n') {
          // Valid closer - flush text and consume markers
          if (textBuffer.isNotEmpty) {
            children.add(Text(content: textBuffer.toString(), span: Span(textStart, scanner.position)));
            textBuffer.clear();
          }
          scanner.advance(markerCount);
          return (children, true);
        }
      }

      // Handle nested inline elements
      final c = scanner.peek;
      switch (c) {
        case '`':
          if (textBuffer.isNotEmpty) {
            children.add(Text(content: textBuffer.toString(), span: Span(textStart, scanner.position)));
            textBuffer.clear();
          }
          final nestedStart = scanner.position;
          final code = tryParseCodeSpan(nestedStart);
          if (code != null) {
            children.add(code);
            continue;
          }
          break;

        case '[':
          if (textBuffer.isNotEmpty) {
            children.add(Text(content: textBuffer.toString(), span: Span(textStart, scanner.position)));
            textBuffer.clear();
          }
          final nestedStart = scanner.position;
          final link = tryParseLink(nestedStart);
          if (link != null) {
            children.add(link);
            continue;
          }
          break;

        case '\n':
          // Newline usually ends emphasis
          break;

        default:
          break;
      }

      // Regular character
      final consumed = scanner.consume();
      if (consumed != null) {
        textBuffer.write(consumed);
      } else {
        break;
      }
    }

    // No closing marker found — return collected text and closed=false
    if (textBuffer.isNotEmpty) {
      children.add(Text(content: textBuffer.toString(), span: Span(textStart, scanner.position)));
      return (children, false);
    }

    return (children, false);
  }

  Inline? tryParseStrikethrough(int start) {
    // Need exactly two tildes
    if (scanner.countChar('~') < 2) {
      return null;
    }
    scanner.advance(2);

    final contentBuffer = StringBuffer();
    final contentStart = scanner.position;

    while (!scanner.isEof) {
      if (scanner.countChar('~') >= 2) {
        final content = contentBuffer.toString();
        if (content.isEmpty) {
          scanner.restore(start);
          return null;
        }

        scanner.advance(2);
        final children = [Text(content: content, span: Span(contentStart, scanner.position - 2))];

        return Strikethrough(children: children, span: Span(start, scanner.position));
      }

      final c = scanner.consume();
      if (c == null || c == '\n') {
        // Newline ends strikethrough
        break;
      }
      contentBuffer.write(c);
    }

    scanner.restore(start);
    return null;
  }

  Inline? tryParseLink(int start) {
    scanner.advance(1); // Skip '['

    // Parse link text
    final textBuffer = StringBuffer();
    int bracketDepth = 1;

    while (!scanner.isEof && bracketDepth > 0) {
      final c = scanner.peek;
      switch (c) {
        case '[':
          bracketDepth++;
          textBuffer.write('[');
          scanner.advance(1);
          break;
        case ']':
          bracketDepth--;
          if (bracketDepth > 0) textBuffer.write(']');
          scanner.advance(1);
          break;
        case '\\':
          scanner.advance(1);
          final next = scanner.consume();
          if (next != null) textBuffer.write(next);
          break;
        case null:
          break;
        default:
          textBuffer.write(c);
          scanner.advance(1);
      }
    }

    final linkText = textBuffer.toString();

    // Inline link (url)
    if (scanner.peek == '(') {
      scanner.advance(1);

      final urlBuffer = StringBuffer();
      int parenDepth = 1;

      // Skip leading whitespace
      scanner.skipSpaces();

      // Angle-bracketed URL
      if (scanner.peek == '<') {
        scanner.advance(1);
        bool angleUrlHasNewline = false;
        while (!scanner.isEof) {
          final c = scanner.peek;
          if (c == '>') {
            scanner.advance(1);
            break;
          } else if (c == '\n') {
            angleUrlHasNewline = true;
            break;
          } else if (c != null) {
            urlBuffer.write(c);
            scanner.advance(1);
          } else {
            break;
          }
        }
        if (angleUrlHasNewline) {
          scanner.restore(start);
          return null;
        }
      } else {
        // Regular URL
        bool urlHasNewline = false;
        while (!scanner.isEof) {
          final c = scanner.peek;
          if (c == '(') {
            parenDepth++;
            urlBuffer.write('(');
            scanner.advance(1);
          } else if (c == ')') {
            parenDepth--;
            if (parenDepth == 0) break;
            urlBuffer.write(')');
            scanner.advance(1);
          } else if (c == ' ' || c == '\t') {
            break;
          } else if (c == '\n') {
            urlHasNewline = true;
            break;
          } else if (c != null) {
            urlBuffer.write(c);
            scanner.advance(1);
          } else {
            break;
          }
        }
        if (urlHasNewline) {
          scanner.restore(start);
          return null;
        }
      }

      final url = urlBuffer.toString();

      // Skip whitespace before optional title
      while (!scanner.isEof && (scanner.peek == ' ' || scanner.peek == '\t' || scanner.peek == '\n')) {
        scanner.advance(1);
      }

      // Optional title
      String title = '';
      final quote = scanner.peek;
      if (quote == '"' || quote == '\'' || quote == '(') {
        scanner.advance(1); // skip opening quote
        final titleBuffer = StringBuffer();
        int titleParenDepth = quote == '(' ? 1 : 0;

        while (!scanner.isEof) {
          final c = scanner.peek;
          if (c == null) break;

          if ((quote == '"' || quote == '\'') && c == quote) {
            scanner.advance(1);
            break;
          } else if (quote == '(') {
            if (c == '(') {
              titleParenDepth++;
              titleBuffer.write('(');
              scanner.advance(1);
            } else if (c == ')') {
              titleParenDepth--;
              if (titleParenDepth == 0) {
                scanner.advance(1);
                break;
              }
              titleBuffer.write(')');
              scanner.advance(1);
            } else {
              titleBuffer.write(c);
              scanner.advance(1);
            }
          } else if (c == '\\') {
            scanner.advance(1);
            final next = scanner.consume();
            if (next != null) titleBuffer.write(next);
          } else {
            titleBuffer.write(c);
            scanner.advance(1);
          }
        }
        title = titleBuffer.toString();
      }

      // Skip whitespace and closing ')'
      scanner.skipSpaces();
      if (scanner.peek == ')') {
        scanner.advance(1);

        final children = parseInlines(linkText);

        if (_containsLink(children)) {
          scanner.restore(start);
          return null;
        }

        return Link(children: children, url: url, title: title, span: Span(start, scanner.position));
      }
    }

    // Reference link [text][label]
    if (scanner.peek == '[') {
      scanner.advance(1);
      final labelBuffer = StringBuffer();
      while (!scanner.isEof) {
        final c = scanner.peek;
        if (c == ']') {
          scanner.advance(1);
          break;
        } else if (c != null) {
          labelBuffer.write(c);
          scanner.advance(1);
        } else {
          break;
        }
      }

      final label = labelBuffer.toString();
      final children = parseInlines(linkText);

      if (_containsLink(children)) {
        scanner.restore(start);
        return null;
      }

      return RefLink(children: children, label: label, span: Span(start, scanner.position));
    }

    // Not a valid link
    scanner.restore(start);
    return null;
  }

  Inline? tryParseFootnoteReference(int start) {
    scanner.advance(1); // Skip '['
    if (scanner.peek != '^') {
      scanner.restore(start);
      return null;
    }
    scanner.advance(1); // Skip '^'

    // Read label (alphanumeric, '-', '_')
    final labelBuffer = StringBuffer();
    while (!scanner.isEof) {
      final c = scanner.peek;
      if (c == ']') break;
      if ((c != null &&
          ((c.codeUnitAt(0) >= 'a'.codeUnitAt(0) && c.codeUnitAt(0) <= 'z'.codeUnitAt(0)) ||
              (c.codeUnitAt(0) >= 'A'.codeUnitAt(0) && c.codeUnitAt(0) <= 'Z'.codeUnitAt(0)) ||
              (c.codeUnitAt(0) >= '0'.codeUnitAt(0) && c.codeUnitAt(0) <= '9'.codeUnitAt(0)) ||
              c == '-' ||
              c == '_'))) {
        labelBuffer.write(c);
        scanner.advance(1);
      } else {
        scanner.restore(start);
        return null;
      }
    }

    final label = labelBuffer.toString();
    if (label.isEmpty || scanner.peek != ']') {
      scanner.restore(start);
      return null;
    }

    scanner.advance(1); // Skip ']'
    return FootnoteReference(label: label, span: Span(start, scanner.position));
  }

  Inline? tryParseImage(int start) {
    scanner.advance(1); // Skip '!'
    if (scanner.peek != '[') {
      scanner.restore(start);
      return null;
    }
    scanner.advance(1); // Skip '['

    // Parse alt text
    final altBuffer = StringBuffer();
    while (!scanner.isEof) {
      final c = scanner.peek;
      if (c == ']') {
        scanner.advance(1);
        break;
      } else if (c == '\\') {
        scanner.advance(1);
        final next = scanner.consume();
        if (next != null) altBuffer.write(next);
      } else if (c != null) {
        altBuffer.write(c);
        scanner.advance(1);
      } else {
        break;
      }
    }
    final alt = altBuffer.toString();

    // Inline image (url)
    if (scanner.peek == '(') {
      scanner.advance(1); // Skip '('
      final urlBuffer = StringBuffer();
      scanner.skipSpaces();

      if (scanner.peek == '<') {
        scanner.advance(1); // Skip '<'
        while (!scanner.isEof) {
          final c = scanner.peek;
          if (c == '>') {
            scanner.advance(1);
            break;
          } else if (c != null) {
            urlBuffer.write(c);
            scanner.advance(1);
          } else {
            break;
          }
        }
      } else {
        while (!scanner.isEof) {
          final c = scanner.peek;
          if (c == ')' || c == ' ' || c == '\t') break;
          if (c != null) {
            urlBuffer.write(c);
            scanner.advance(1);
          } else {
            break;
          }
        }
      }

      final url = urlBuffer.toString();
      scanner.skipSpaces();

      // Optional title
      String title = '';
      final peek = scanner.peek;
      if (peek == '"' || peek == "'") {
        final quote = scanner.consume() ?? '"';
        final titleBuffer = StringBuffer();
        while (!scanner.isEof) {
          final c = scanner.peek;
          if (c == quote) {
            scanner.advance(1);
            break;
          } else if (c != null) {
            titleBuffer.write(c);
            scanner.advance(1);
          } else {
            break;
          }
        }
        title = titleBuffer.toString();
      }

      scanner.skipSpaces();
      if (scanner.peek == ')') {
        scanner.advance(1);
        return Image(alt: alt, url: url, title: title, span: Span(start, scanner.position));
      }
    }

    // Reference image ![alt][ref]
    if (scanner.peek == '[') {
      scanner.advance(1);
      final labelBuffer = StringBuffer();
      while (!scanner.isEof) {
        final c = scanner.peek;
        if (c == ']') {
          scanner.advance(1);
          break;
        } else if (c != null) {
          labelBuffer.write(c);
          scanner.advance(1);
        } else {
          break;
        }
      }
      return RefImage(alt: alt, label: labelBuffer.toString(), span: Span(start, scanner.position));
    }

    scanner.restore(start);
    return null;
  }

  Inline? tryParseAutolink(int start) {
    scanner.advance(1); // Skip '<'

    final urlBuffer = StringBuffer();
    bool isEmail = false;

    while (!scanner.isEof) {
      final c = scanner.peek;
      if (c == '>') {
        scanner.advance(1);
        final url = urlBuffer.toString();

        // Check if it's an email
        if (url.contains('@') && !url.startsWith('http')) {
          isEmail = true;
        }

        return Autolink(url: url, isEmail: isEmail, span: Span(start, scanner.position));
      } else if (c == ' ' || c == '\t' || c == '\n') {
        // Invalid autolink
        scanner.restore(start);
        return null;
      } else if (c != null) {
        urlBuffer.write(c);
        scanner.advance(1);
      } else {
        break;
      }
    }

    // No closing '>' found
    scanner.restore(start);
    return null;
  }

  Inline? tryParseHardBreak(int start) {
    final spaceCount = scanner.countChar(' ');
    if (spaceCount < 2) {
      return null;
    }
    scanner.advance(spaceCount);

    if (scanner.peek == '\n') {
      scanner.advance(1);
      // Skip leading spaces after newline
      while (scanner.peek == ' ') {
        scanner.advance(1);
      }
      return HardBreak(style: HardBreakStyle.twoSpaces, span: Span(start, scanner.position));
    }

    // Not followed by newline, restore
    scanner.restore(start);
    return null;
  }

  /// Kiểm tra chuỗi toàn khoảng trắng
  bool isAllSpaces(String s) {
    for (var c in s.runes) {
      if (c != 0x20) return false; // 0x20 = ' '
    }
    return true;
  }
}

bool _isPunctuation(String c) {
  const punctuations = '!"#\$%&\'()*+,-./:;<=>?@[\\]^_`{|}~';
  return c.length == 1 && punctuations.contains(c);
}


class _Delimiter {
  final int pos;       
  final String marker; 
  final int length;    
  int remaining;       
  final bool canOpen;  
  final bool canClose; 
  bool active;         

  _Delimiter({
    required this.pos,
    required this.marker,
    required this.length,
    required this.remaining,
    required this.canOpen,
    required this.canClose,
    this.active = true,
  });
}

class _EmphasisMatch {
  final int openerPos;
  final int closerPos;
  final String marker;
  final bool isStrong;

  const _EmphasisMatch(this.openerPos, this.closerPos, this.marker, this.isStrong);
}

List<Inline> _parseInlinesWithDelimiterStack(String text) {
  final chars = text.runes.toList();
  final len = chars.length;

  // Phase 1: Collect all delimiters
  final delimiters = <_Delimiter>[];
  int i = 0;
  while (i < len) {
    final c = String.fromCharCode(chars[i]);
    if (c == '*' || c == '_') {
      final start = i;
      final marker = c;
      int count = 0;
      while (i < len && String.fromCharCode(chars[i]) == marker) {
        count++;
        i++;
      }

      String? before = start > 0 ? String.fromCharCode(chars[start - 1]) : null;
      String? after = i < len ? String.fromCharCode(chars[i]) : null;

      bool beforeIsWhitespace = before == null ? true : _isUnicodeWhitespace(before);
      bool beforeIsPunctuation = before == null ? false : _isUnicodePunctuation(before);
      bool afterIsWhitespace = after == null ? true : _isUnicodeWhitespace(after);
      bool afterIsPunctuation = after == null ? false : _isUnicodePunctuation(after);

      bool leftFlanking = !afterIsWhitespace &&
          (!afterIsPunctuation || beforeIsWhitespace || beforeIsPunctuation);
      bool rightFlanking = !beforeIsWhitespace &&
          (!beforeIsPunctuation || afterIsWhitespace || afterIsPunctuation);

      bool canOpen, canClose;
      if (marker == '_') {
        canOpen = leftFlanking && (!rightFlanking || beforeIsPunctuation);
        canClose = rightFlanking && (!leftFlanking || afterIsPunctuation);
      } else {
        canOpen = leftFlanking;
        canClose = rightFlanking;
      }

      if (canOpen || canClose) {
        delimiters.add(_Delimiter(
          pos: start,
          marker: marker,
          length: count,
          remaining: count,
          canOpen: canOpen,
          canClose: canClose,
          active: true,
        ));
      }
    } else {
      i++;
    }
  }

  // Phase 2: Process delimiters to find matching pairs
  final matches = <_EmphasisMatch>[];
  for (int closerIdx = 0; closerIdx < delimiters.length; closerIdx++) {
    final closer = delimiters[closerIdx];
    if (!closer.canClose || closer.remaining == 0) continue;

    for (int openerIdx = closerIdx - 1; openerIdx >= 0; openerIdx--) {
      final opener = delimiters[openerIdx];
      if (!opener.canOpen || opener.remaining == 0 || !opener.active) continue;
      if (opener.marker != closer.marker) continue;

      // CommonMark multiple-of-3 rule
      if ((opener.canOpen && opener.canClose) || (closer.canOpen && closer.canClose)) {
        if ((opener.length + closer.length) % 3 == 0) {
          if (opener.length % 3 != 0 || closer.length % 3 != 0) continue;
        }
      }

      int useCount = (opener.remaining >= 2 && closer.remaining >= 2) ? 2 : 1;
      bool isStrong = useCount == 2;
      int openerEnd = opener.pos + opener.length - opener.remaining + useCount;
      int closerStart = closer.pos + (closer.length - closer.remaining);

      matches.add(_EmphasisMatch(openerEnd - useCount, closerStart, opener.marker, isStrong));

      delimiters[openerIdx].remaining -= useCount;
      delimiters[closerIdx].remaining -= useCount;

      // Deactivate delimiters between opener and closer
      for (int j = openerIdx + 1; j < closerIdx; j++) {
        delimiters[j].active = false;
      }

      break;
    }
  }

  // Phase 3: Build inline elements
  final result = <Inline>[];
  if (matches.isEmpty) {
    result.addAll(parseSegmentSimple(text, 0));
  } else {
    _buildInlinesFromMatches(text, chars, matches, result);
  }

  return result;
}

void _buildInlinesFromMatches(
  String text,
  List<int> chars, // List of char codes
  List<_EmphasisMatch> matches,
  List<Inline> result,
) {
  // Sort matches by opener position
  final sorted = List<_EmphasisMatch>.from(matches);
  sorted.sort((a, b) => a.openerPos.compareTo(b.openerPos));

  _buildInlinesRecursive(
    text,
    chars,
    0,
    chars.length,
    sorted,
    0,
    sorted.length,
    result,
  );
}

void _buildInlinesRecursive(
  String text,
  List<int> chars,
  int start,
  int end,
  List<_EmphasisMatch> matches,
  int matchStart,
  int matchEnd,
  List<Inline> result,
) {
  int pos = start;
  for (int i = matchStart; i < matchEnd; i++) {
    final match = matches[i];
    final openerPos = match.openerPos;
    final closerPos = match.closerPos;
    final marker = match.marker;
    final isStrong = match.isStrong;

    if (openerPos < start || closerPos > end || openerPos < pos) continue;
    final markerLen = isStrong ? 2 : 1;

    // Add text before this emphasis
    if (openerPos > pos) {
      final segment = text.substring(pos, openerPos);
      final segmentInlines = parseSegmentSimple(segment, pos);
      result.addAll(segmentInlines);
    }

    // Build children for this emphasis
    final children = <Inline>[];
    final contentStart = openerPos + markerLen;
    final contentEnd = closerPos;

    // Find nested matches within this emphasis
    int nestedStart = i + 1;
    int nestedEnd = i + 1;
    while (nestedEnd < matchEnd) {
      final nested = matches[nestedEnd];
      if (nested.openerPos >= contentStart && nested.closerPos <= contentEnd) {
        nestedEnd += 1;
      } else {
        break;
      }
    }

    if (nestedStart < nestedEnd) {
      // Has nested emphasis
      _buildInlinesRecursive(
        text,
        chars,
        contentStart,
        contentEnd,
        matches,
        nestedStart,
        nestedEnd,
        children,
      );
    } else {
      // No nested emphasis
      final content = text.substring(contentStart, contentEnd);
      final contentInlines = parseSegmentSimple(content, contentStart);
      children.addAll(contentInlines);
    }

    // Create emphasis or strong node
    final emMarker =
        marker == '*' ? EmphasisMarker.asterisk : EmphasisMarker.underscore;
    final span = Span(openerPos, closerPos + markerLen);
    if (isStrong) {
      result.add(Strong(marker: emMarker, children: children, span: span));
    } else {
      result.add(Emphasis(marker: emMarker, children: children, span: span));
    }

    pos = closerPos + markerLen;
  }

  // Add remaining text
  if (pos < end) {
    final segment = text.substring(pos, end);
    final segmentInlines = parseSegmentSimple(segment, pos);
    result.addAll(segmentInlines);
  }
}

List<Inline> parseSegmentSimple(String text, int offset) {
  final scanner = Scanner(text);
  final result = <Inline>[];
  final textBuf = StringBuffer();
  int textStart = 0;

  while (!scanner.isEof) {
    final pos = scanner.position;
    final c = scanner.peek;

    if (c == '`') {
      // Code span
      final backtickCount = scanner.countChar('`');
      scanner.advance(backtickCount);

      final contentBuf = StringBuffer();
      bool foundClosing = false;

      while (!scanner.isEof) {
        final closingCount = scanner.countChar('`');
        if (closingCount == backtickCount) {
          foundClosing = true;
          final content = contentBuf.toString();
          scanner.advance(closingCount);

          // Flush text buffer
          if (textBuf.isNotEmpty) {
            result.add(Text(
              content: textBuf.toString(),
              span: Span(textStart + offset, pos + offset),
            ));
            textBuf.clear();
          }

          // Trim single leading/trailing space if not all spaces
          String trimmed = content;
          if (content.length >= 2) {
            final chars = content.runes.toList();
            if (chars.first == ' '.codeUnitAt(0) &&
                chars.last == ' '.codeUnitAt(0) &&
                !_isAllSpaces(content)) {
              trimmed = content.substring(1, content.length - 1);
            }
          }

          result.add(Code(
            content: trimmed,
            backtickCount: backtickCount,
            span: Span(pos + offset, scanner.position + offset),
          ));
          textStart = scanner.position;
          break;
        } else if (closingCount > 0) {
          contentBuf.write('`' * closingCount);
          scanner.advance(closingCount);
        } else {
          final ch = scanner.consume();
          if (ch != null) contentBuf.write(ch);
        }
      }

      if (!foundClosing) {
        textBuf.write('`' * backtickCount);
        textBuf.write(contentBuf.toString());
      }

    } else if (c == '[') {
      final linkParser = _InlineParser(scanner);
      final link = linkParser.tryParseLink(pos);
      if (link != null) {
        if (textBuf.isNotEmpty) {
          result.add(Text(
            content: textBuf.toString(),
            span: Span(textStart + offset, pos + offset),
          ));
          textBuf.clear();
        }
        result.add(link);
        textStart = scanner.position;
      } else {
        textBuf.write('[');
        scanner.advance(1);
      }

    } else if (c == '!' && scanner.peekAt(1) == '[') {
      final imgParser = _InlineParser(scanner);
      final img = imgParser.tryParseImage(pos);
      if (img != null) {
        if (textBuf.isNotEmpty) {
          result.add(Text(
            content: textBuf.toString(),
            span: Span(textStart + offset, pos + offset),
          ));
          textBuf.clear();
        }
        result.add(img);
        textStart = scanner.position;
      } else {
        textBuf.write('!');
        scanner.advance(1);
      }

    } else if (c == '<') {
      final autoParser = _InlineParser(scanner);
      final autolink = autoParser.tryParseAutolink(pos);
      if (autolink != null) {
        if (textBuf.isNotEmpty) {
          result.add(Text(
            content: textBuf.toString(),
            span: Span(textStart + offset, pos + offset),
          ));
          textBuf.clear();
        }
        result.add(autolink);
        textStart = scanner.position;
      } else {
        textBuf.write('<');
        scanner.advance(1);
      }

    } else if (c == '\n') {
      // Handle hard/soft break
      final content = textBuf.toString();
      final trimmed = content.trimRight();
      final trailingSpaces = content.length - trimmed.length;
      final isHardBreak = trailingSpaces >= 2;

      if (trimmed.isNotEmpty) {
        result.add(Text(
          content: trimmed,
          span: Span(textStart + offset, pos - trailingSpaces + offset),
        ));
      }

      textBuf.clear();
      scanner.advance(1);
      while (scanner.peek == ' ') {
        scanner.advance(1);
      }

      if (isHardBreak) {
        result.add(HardBreak(
          style: HardBreakStyle.twoSpaces,
          span: Span(pos - trailingSpaces + offset, scanner.position + offset),
        ));
      } else {
        result.add(SoftBreak(
          span: Span(pos + offset, scanner.position + offset),
        ));
      }

      textStart = scanner.position;

    } else if (c != null) {
      textBuf.write(c);
      scanner.advance(1);
    } else {
      break;
    }
  }

  // Flush remaining text
  if (textBuf.isNotEmpty) {
    result.add(Text(
      content: textBuf.toString(),
      span: Span(textStart + offset, scanner.position + offset),
    ));
  }

  return result;
}

bool _isUnicodeWhitespace(String? ch) {
  if (ch == null || ch.isEmpty) return false;
  final code = ch.codeUnitAt(0);

  // Basic ASCII whitespace
  if (code == 0x20 || code == 0x09 || code == 0x0A || code == 0x0B ||
      code == 0x0C || code == 0x0D) {
    return true;
  }

  // Unicode whitespace characters
  const unicodeSpaces = [
    0x00A0, // NO-BREAK SPACE
    0x1680, // OGHAM SPACE MARK
    0x2000, 0x2001, 0x2002, 0x2003, 0x2004,
    0x2005, 0x2006, 0x2007, 0x2008, 0x2009,
    0x200A, // EN/EM SPACES
    0x2028, // LINE SEPARATOR
    0x2029, // PARAGRAPH SEPARATOR
    0x202F, // NARROW NO-BREAK SPACE
    0x205F, // MEDIUM MATHEMATICAL SPACE
    0x3000, // IDEOGRAPHIC SPACE
  ];

  return unicodeSpaces.contains(code);
}

bool _isUnicodePunctuation(String? ch) {
  if (ch == null || ch.isEmpty) return false;
  final code = ch.codeUnitAt(0);

  // ASCII punctuation
  if ((code >= 33 && code <= 47) ||  // ! " # $ % & ' ( ) * + , - . /
      (code >= 58 && code <= 64) ||  // : ; < = > ? @
      (code >= 91 && code <= 96) ||  // [ \ ] ^ _ `
      (code >= 123 && code <= 126)) { // { | } ~
    return true;
  }

  // Common Unicode punctuation ranges
  // Note: not exhaustive, but covers most common cases
  const punctuationRanges = [
    [0x2000, 0x206F], // General Punctuation
    [0x2E00, 0x2E7F], // Supplemental Punctuation
    [0x3000, 0x303F], // CJK Symbols and Punctuation
  ];

  for (var range in punctuationRanges) {
    if (code >= range[0] && code <= range[1]) {
      return true;
    }
  }

  return false;
}

bool _isAllSpaces(String s) {
  for (var c in s.runes) {
    if (c != 0x20) { // 0x20 = ' '
      return false;
    }
  }
  return true;
}
