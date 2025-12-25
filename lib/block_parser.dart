// ignore_for_file: curly_braces_in_flow_control_structures

part of 'parser.dart';

class _BlockParser {
  final Scanner scanner;
  final List<LinkDefinition> definitions;
  final bool strict;

  _BlockParser(this.scanner, [this.strict = false]) : definitions = [];

  ParseResult parseDocument() {
    final start = scanner.position;

    final frontmatter = _tryParseFrontmatter();

    final children = _parseBlocks();

    

    return ParseResult(
      document: Document(frontmatter: frontmatter, children: children, span: Span(start, scanner.position)),
      definitions: definitions,
    );
  }

  Frontmatter? _tryParseFrontmatter() {
    final start = scanner.position;

    // Must start at beginning of document
    if (start != 0) return null;

    // Check for opening ---
    if (!scanner.matches('---')) return null;
    scanner.advance(3);

    // Skip to end of line
    scanner.skipSpaces();
    if (!(scanner.peek == '\n' || scanner.isEof)) {
      scanner.restore(start);
      return null;
    }
    if (scanner.peek == '\n') {
      scanner.advance(1);
    }

    // Read YAML content until closing ---
    final yamlBuf = StringBuffer();
    var foundClosing = false;

    while (!scanner.isEof) {
      if (scanner.matches('---')) {
        scanner.advance(3);
        scanner.skipSpaces();
        if (scanner.peek == '\n' || scanner.isEof) {
          if (scanner.peek == '\n') scanner.advance(1);
          foundClosing = true;
          break;
        }
        // Not a valid closing, continue reading
        yamlBuf.write('---');
      } else {
        final line = scanner.readLine();
        yamlBuf.write(line);
        if (scanner.peek == '\n') {
          yamlBuf.write('\n');
          scanner.advance(1);
        }
      }
    }

    // Must have found closing --- to be valid frontmatter
    if (!foundClosing) {
      scanner.restore(start);
      return null;
    }

    final raw = yamlBuf.toString();
    final entries = parseSimpleYaml(raw);

    return Frontmatter(raw: raw, entries: Map.fromEntries(entries), span: Span(start, scanner.position));
  }

  List<Block> _parseBlocks() {
    final blocks = <Block>[];

    while (!scanner.isEof) {
      final blankStart = scanner.position;
      int blankCount = 0;

      while (!scanner.isEof && scanner.isBlankLine()) {
        blankCount += 1;
        scanner.skipLine();
      }

      if (blankCount > 0) {
        blocks.add(BlankLines(count: blankCount, span: Span(blankStart, scanner.position)));
      }

      if (scanner.isEof) break;

      final block = _parseBlock();

      if (block != null) {
        blocks.add(block);
      } else {
        scanner.skipLine();
      }
    }

    return blocks;
  }

  Block? _parseBlock() {
    final start = scanner.position;
    final indent = scanner.countLeadingSpaces();

    

    Block? tryBlock(Block? Function() parseFn) {
      final block = parseFn();
      if (block != null) return block;
      scanner.restore(start);
      return null;
    }

    // Thematic break
    final thematic = tryBlock(() => _tryParseThematicBreak(start));
    if (thematic != null) return thematic;

    // ATX heading
    final atx = tryBlock(() => _tryParseAtxHeading(start));
    if (atx != null) return atx;

    // Fenced code block
    final fenced = tryBlock(() => _tryParseFencedCode(start, indent));
    if (fenced != null) return fenced;

    // Blockquote
    final blockquote = tryBlock(() => _tryParseBlockquote(start));
    if (blockquote != null) return blockquote;

    // List (bullet or ordered)
    final list = tryBlock(() => _tryParseList(start));
    if (list != null) return list;

    // Indented code block (4+ spaces)
    if (indent >= 4) {
      final indented = tryBlock(() => _tryParseIndentedCode(start));
      if (indented != null) return indented;
    }

    // Setext heading
    final setext = tryBlock(() => _tryParseSetextHeading(start));
    if (setext != null) return setext;

    // HTML block
    final html = tryBlock(() => _tryParseHtmlBlock(start));
    if (html != null) return html;

    // GFM Table
    final table = tryBlock(() => _tryParseTable(start));
    if (table != null) return table;

    // GFM Footnote definition
    final footnote = tryBlock(() => _tryParseFootnoteDefinition(start));
    if (footnote != null) return footnote;

    // Link reference definition (does not produce block)
    final linkDefinition = _tryParseLinkDefinition(start);

    if (linkDefinition != null) return null;
    scanner.restore(start);

    // Default: paragraph
    return _parseParagraph(start);
  }

  Block? _tryParseThematicBreak(int start) {
    final leading = _readLeadingTrivia();

    final c = scanner.peek;
    if (c != '-' && c != '*' && c != '_') {
      return null;
    }
    final marker = c!;

    int count = 0;
    while (!scanner.isEof) {
      final p = scanner.peek;
      if (p == '\n') break;

      if (p == marker) {
        count++;
        scanner.advance(1);
      } else if (p == ' ' || p == '\t') {
        scanner.advance(1);
      } else {
        return null;
      }
    }

    if (count < 3) return null;

    final trailing = _readTrailingTrivia();

    return ThematicBreak(
      marker: marker,
      count: count,
      span: Span(start, scanner.position),
      leadingTrivia: leading,
      trailingTrivia: trailing,
    );
  }

  Block? _tryParseAtxHeading(int start) {
    final leading = _readLeadingTrivia();

    final level = scanner.countChar('#');

    if (level < 1 || level > 6) return null;

    scanner.advance(level);

    switch (scanner.peek) {
      case ' ' || '\t' || '\n' || null:
        break;
      default:
        return null;
    }

    scanner.skipSpaces();
    final line = scanner.readLine();

    final (content, closingHashes) = _parseHeadingContent(line);

    if (scanner.peek == '\n') {
      scanner.advance(1);
    }

    final trailing = Trivia.empty();

    final children = parseInlines(content, strict);

    

    return Heading(
      level: level,
      style: HeadingStyle.atx,
      children: children,
      closingHashes: closingHashes,
      span: Span(start, scanner.position),
      leadingTrivia: leading,
      trailingTrivia: trailing,
    );
  }

  (String, int) _parseHeadingContent(String line) {
    final trimmed = line.replaceFirst(RegExp(r"[ \t]+$"), "").toString();

    int hashCount = 0;
    int idx = trimmed.length - 1;

    while (idx >= 0) {
      if (trimmed.runes.elementAtOrNull(idx) == "#".codeUnitAt(0)) {
        hashCount += 1;
        idx -= 1;
      } else {
        break;
      }
    }

    if (hashCount > 0 && idx >= 0) {
      if (![' '.codeUnitAt(0), '\t'.codeUnitAt(0)].contains(trimmed.runes.elementAtOrNull(idx))) {
        return (trimmed, 0);
      }
    }

    if (hashCount > 0) {
      final content = trimmed.substring(0, idx + 1).replaceAll(RegExp(r"[ \t]+$"), "");
      return (content, hashCount);
    }

    return (trimmed, 0);
  }

  Block? _tryParseFencedCode(int start, int indent) {
    if (indent > 3) return null;
    final leading = _readLeadingTrivia();
    final fenceChar = scanner.peek == '`' || scanner.peek == '~' ? scanner.peek : null;

    if (fenceChar == null) return null;

    final fenceMarker = fenceChar == '`' ? FenceMarker.backtick : FenceMarker.tilde;

    final fenceLength = scanner.countChar(fenceChar);

    if (fenceLength < 3) {
      return null;
    }
    scanner.advance(fenceLength);

    scanner.skipSpaces();
    final info = scanner.readLine().replaceAll(r"[ \t]+$", "");

    if (scanner.peek == '\n') {
      scanner.advance(1);
    }

    final codeBuf = StringBuffer();

    while (!scanner.isEof) {
      final lineIndent = scanner.countLeadingSpaces();

      if (lineIndent <= 3) {
        int saved = scanner.position;
        scanner.skipSpaces();
        if (scanner.countChar(fenceChar) >= fenceLength) {
          scanner.advance(scanner.countChar(fenceChar));
          scanner.skipSpaces();
          if (scanner.peek == "\n" || scanner.isEof) {
            if (scanner.peek == "\n") {
              scanner.advance(1);
            }
            break;
          }
        }

        scanner.restore(saved);
      }

      final line = scanner.readLine();
      final stripped = _stripIndent(line, indent);
      codeBuf.write(stripped);
      if (scanner.peek == '\n') {
        codeBuf.write('\n');
        scanner.advance(1);
      }
    }
    final trailing = Trivia.empty();
    return FencedCode(
      fenceMarker: fenceMarker,
      fenceLength: fenceLength,
      info: info,
      code: codeBuf.toString(),
      indent: indent,
      span: Span(start, scanner.position),
      leadingTrivia: leading,
      trailingTrivia: trailing,
    );
  }

  String _stripIndent(String line, int n) {
    int stripped = 0;
    int idx = 0;
    while (idx < line.length && stripped < n) {
      final code = line.runes.elementAtOrNull(idx);
      if (code == null) break;
      switch (String.fromCharCode(code)) {
        case ' ':
          stripped++;
          idx++;
        case '\t':
          stripped += 4;
          idx++;
        default:
          break;
      }
    }
    return line.substring(idx, line.length);
  }

  Block? _tryParseIndentedCode(int start) {
    final leading = Trivia.empty();
    final codeBuf = StringBuffer();

    while (!scanner.isEof) {
      final lineStart = scanner.position;

      final indent = scanner.countLeadingSpaces();
      if (indent < 4 && !scanner.isBlankLine()) {
        scanner.restore(lineStart);
        break;
      }

      if (scanner.isBlankLine()) {
        codeBuf.write('\n');
        scanner.skipLine();
      } else {
        // Skip 4 spaces
        scanner.advance(4);
        final line = scanner.readLine();
        codeBuf.write(line);
        if (scanner.peek == '\n') {
          codeBuf.write('\n');
          scanner.advance(1);
        }
      }
    }

    final code = codeBuf.toString().replaceAll(RegExp(r"\n+$"), "");
    if (code.isEmpty) return null;

    return IndentedCode(
      code: code,
      span: Span(start, scanner.position),
      leadingTrivia: leading,
      trailingTrivia: Trivia.empty(),
    );
  }

  Block? _tryParseBlockquote(int start) {
    final leading = _readLeadingTrivia();

    if (scanner.peek != '>') return null;

    final contentBuf = StringBuffer();
    bool first = true;

    while (!scanner.isEof) {
      final lineStart = scanner.position;
      scanner.skipSpaces();

      if (scanner.peek == '>') {
        scanner.advance(1);
        if (scanner.peek == ' ') {
          scanner.advance(1);
        }

        final line = scanner.readLine();
        if (!first) contentBuf.write('\n');
        contentBuf.write(line);
        first = false;

        if (scanner.peek == '\n') {
          scanner.advance(1);
        }
      } else {
        // Line without > ends blockquote
        scanner.restore(lineStart);
        break;
      }
    }

    final content = contentBuf.toString();
    final innerScanner = Scanner(content);
    final innerParser = _BlockParser(innerScanner, strict);
    final innerResult = innerParser.parseDocument();

    // Merge definitions
    definitions.addAll(innerResult.definitions);

    return Blockquote(
      children: innerResult.document.children,
      span: Span(start, scanner.position),
      leadingTrivia: leading,
      trailingTrivia: Trivia.empty(),
    );
  }

  Block? _tryParseList(int start) {
    final leading = _readLeadingTrivia();

    final markerResult = _detectListMarker();
    if (markerResult == null) return null;

    final markerKind = markerResult.$1;
    final markerWidth = markerResult.$2;

    if (markerKind is _BulletMarkerKind) {
      return _parseBulletList(start, leading, markerKind.marker, markerWidth);
    } else if (markerKind is _OrderedMarkerKind) {
      return _parseOrderedList(start, leading, markerKind.startNum, markerKind.delimiter, markerWidth);
    } else {
      return null;
    }
  }

  (_ListMarkerKind, int)? _detectListMarker() {
    final saved = scanner.position;

    // Check bullet markers
    switch (scanner.peek) {
      case '-':
        scanner.advance(1);
        if (scanner.peek == ' ' || scanner.peek == '\t') {
          scanner.restore(saved);
          return (_BulletMarkerKind(BulletMarker.dash), 2);
        }
        break;
      case '*':
        scanner.advance(1);
        if (scanner.peek == ' ' || scanner.peek == '\t') {
          scanner.restore(saved);
          return (_BulletMarkerKind(BulletMarker.asterisk), 2);
        }
        break;
      case '+':
        scanner.advance(1);
        if (scanner.peek == ' ' || scanner.peek == '\t') {
          scanner.restore(saved);
          return (_BulletMarkerKind(BulletMarker.plus), 2);
        }
        break;
    }
    scanner.restore(saved);

    // Check ordered list (e.g., 1. or 1))
    if (scanner.peek != null && RegExp(r'\d').hasMatch(scanner.peek!)) {
      int num = 0;
      int digits = 0;

      while (scanner.peek != null && RegExp(r'\d').hasMatch(scanner.peek!)) {
        num = num * 10 + int.parse(scanner.peek!);
        scanner.advance(1);
        digits += 1;
        if (digits > 9) {
          scanner.restore(saved);
          return null;
        }
      }

      if (scanner.peek == '.') {
        scanner.advance(1);
        if (scanner.peek == ' ' || scanner.peek == '\t') {
          scanner.restore(saved);
          return (_OrderedMarkerKind(num, OrderedDelimiter.dot), digits + 2);
        }
      } else if (scanner.peek == ')') {
        scanner.advance(1);
        if (scanner.peek == ' ' || scanner.peek == '\t') {
          scanner.restore(saved);
          return (_OrderedMarkerKind(num, OrderedDelimiter.paren), digits + 2);
        }
      }
    }

    scanner.restore(saved);
    return null;
  }

  Block? _parseBulletList(int start, Trivia leading, BulletMarker marker, int markerWidth) {
    final items = <ListItem>[];
    bool tight = true;

    while (!scanner.isEof) {
      final itemStart = scanner.position;
      final markerOffset = scanner.skipSpaces();

      // Check marker matches
      BulletMarker? currentMarker;
      switch (scanner.peek) {
        case '-':
          currentMarker = BulletMarker.dash;
          break;
        case '*':
          currentMarker = BulletMarker.asterisk;
          break;
        case '+':
          currentMarker = BulletMarker.plus;
          break;
      }

      if (currentMarker != marker) {
        scanner.restore(itemStart);
        break;
      }

      scanner.advance(1); // Skip marker
      final contentOffset = scanner.skipSpaces();
      final actualOffset = contentOffset == 0 ? 1 : contentOffset;

      // Parse item content
      final item = _parseListItem(itemStart, markerOffset, actualOffset);
      items.add(item);

      // Check for blank lines (affects tight/loose)
      if (!scanner.isEof && scanner.isBlankLine()) {
        tight = false;
        while (!scanner.isEof && scanner.isBlankLine()) {
          scanner.skipLine();
        }
      }
    }

    if (items.isEmpty) return null;

    return BulletList(
      marker: marker,
      tight: tight,
      items: items,
      span: Span(start, scanner.position),
      leadingTrivia: leading,
      trailingTrivia: Trivia.empty(),
    );
  }

  Block? _parseOrderedList(int start, Trivia leading, int startNum, OrderedDelimiter delimiter, int markerWidth) {
    final items = <ListItem>[];
    bool tight = true;

    while (!scanner.isEof) {
      final itemStart = scanner.position;
      final markerOffset = scanner.skipSpaces();

      // Check for ordered marker with same delimiter
      final markerResult = _detectListMarker();
      if (markerResult == null || markerResult.$1 is! _OrderedMarkerKind) {
        scanner.restore(itemStart);
        break;
      }
      final orderedMarker = markerResult.$1 as _OrderedMarkerKind;
      if (orderedMarker.delimiter != delimiter) {
        scanner.restore(itemStart);
        break;
      }

      // Skip number
      while (scanner.peek != null && RegExp(r'\d').hasMatch(scanner.peek!)) {
        scanner.advance(1);
      }
      scanner.advance(1); // Skip . or )
      final contentOffset = scanner.skipSpaces();
      final actualOffset = contentOffset == 0 ? 1 : contentOffset;

      // Parse item content
      final item = _parseListItem(itemStart, markerOffset, actualOffset);
      items.add(item);

      // Check for blank lines
      if (!scanner.isEof && scanner.isBlankLine()) {
        tight = false;
        while (!scanner.isEof && scanner.isBlankLine()) {
          scanner.skipLine();
        }
      }
    }

    if (items.isEmpty) return null;

    return OrderedList(
      start: startNum,
      delimiter: delimiter,
      tight: tight,
      items: items,
      span: Span(start, scanner.position),
      leadingTrivia: leading,
      trailingTrivia: Trivia.empty(),
    );
  }

  ListItem _parseListItem(int start, int markerOffset, int contentOffset) {
    // Parse first line content
    final contentBuf = StringBuffer();
    final line = scanner.readLine();
    contentBuf.write(line);
    if (scanner.peek == '\n') {
      scanner.advance(1);
    }

    final content = contentBuf.toString();
    final children = <Block>[];

    // Check for task list checkbox: [ ], [x], [X]
    final taskMatch = _parseTaskCheckbox(content);
    final bool? checked = taskMatch.$1;
    final String actualContent = taskMatch.$2 ?? content;

    if (actualContent.isNotEmpty) {
      final inlineContent = parseInlines(actualContent, strict);
      children.add(
        Paragraph(
          children: inlineContent,
          span: Span(start, scanner.position),
          leadingTrivia: Trivia.empty(),
          trailingTrivia: Trivia.empty(),
        ),
      );
    }

    // Check for nested content (indented continuation)
    final minIndent = markerOffset + 1 + contentOffset;

    while (!scanner.isEof && !scanner.isBlankLine()) {
      final saved = scanner.position;
      final indent = scanner.skipSpaces();

      if (indent < minIndent) {
        scanner.restore(saved);
        break;
      }

      // Check for nested bullet list
      switch (scanner.peek) {
        case '-':
        case '*':
        case '+':
          BulletMarker nestedMarker;
          switch (scanner.peek) {
            case '-':
              nestedMarker = BulletMarker.dash;
              break;
            case '*':
              nestedMarker = BulletMarker.asterisk;
              break;
            case '+':
              nestedMarker = BulletMarker.plus;
              break;
            default:
              throw StateError('Unreachable');
          }
          scanner.restore(saved);
          final nestedList = _parseNestedBulletList(nestedMarker, minIndent);
          if (nestedList != null) {
            children.add(nestedList);
          } else {
            break;
          }
          break;
        default:
          scanner.restore(saved);
          break;
      }
    }

    return ListItem(
      children: children,
      checked: checked,
      markerOffset: markerOffset,
      contentOffset: contentOffset,
      span: Span(start, scanner.position),
    );
  }

  Block? _parseNestedBulletList(BulletMarker marker, int minIndent) {
    final items = <ListItem>[];
    bool tight = true;

    while (!scanner.isEof) {
      final itemStart = scanner.position;
      final markerOffset = scanner.skipSpaces();

      // Must have at least minIndent spaces
      if (markerOffset < minIndent) {
        scanner.restore(itemStart);
        break;
      }

      // Check marker matches
      BulletMarker? currentMarker;
      switch (scanner.peek) {
        case '-':
          currentMarker = BulletMarker.dash;
          break;
        case '*':
          currentMarker = BulletMarker.asterisk;
          break;
        case '+':
          currentMarker = BulletMarker.plus;
          break;
        default:
          currentMarker = null;
          break;
      }

      if (currentMarker != marker) {
        scanner.restore(itemStart);
        break;
      }

      scanner.advance(1); // Skip marker
      final contentOffset = scanner.skipSpaces();
      final actualOffset = contentOffset == 0 ? 1 : contentOffset;

      // Parse item content (non-recursive to avoid deep nesting issues)
      final item = _parseNestedListItem(itemStart, markerOffset, actualOffset);
      items.add(item);

      // Check for blank lines
      if (!scanner.isEof && scanner.isBlankLine()) {
        tight = false;
        while (!scanner.isEof && scanner.isBlankLine()) {
          scanner.skipLine();
        }
      }
    }

    if (items.isEmpty) return null;

    return BulletList(
      marker: marker,
      tight: tight,
      items: items,
      span: Span(items[0].span.from, scanner.position),
      leadingTrivia: Trivia.empty(),
      trailingTrivia: Trivia.empty(),
    );
  }

  ListItem _parseNestedListItem(int start, int markerOffset, int contentOffset) {
    // Parse first line content
    final contentBuf = StringBuffer();
    final line = scanner.readLine();
    contentBuf.write(line);
    if (scanner.peek == '\n') {
      scanner.advance(1);
    }

    final content = contentBuf.toString();
    final children = <Block>[];

    // Check for task list checkbox: [ ], [x], [X]
    final taskMatch = _parseTaskCheckbox(content);
    final bool? checked = taskMatch.$1;
    final String actualContent = taskMatch.$2 ?? content;

    if (actualContent.isNotEmpty) {
      final inlineContent = parseInlines(actualContent, strict);
      children.add(
        Paragraph(
          children: inlineContent,
          span: Span(start, scanner.position),
          leadingTrivia: Trivia.empty(),
          trailingTrivia: Trivia.empty(),
        ),
      );
    }

    return ListItem(
      children: children,
      checked: checked,
      markerOffset: markerOffset,
      contentOffset: contentOffset,
      span: Span(start, scanner.position),
    );
  }

  /// Skip first n characters of a string
  String _skipNChars(String s, int n) {
    if (s.length <= n) return "";
    return s.substring(n);
  }

  /// Parse task list checkbox: [ ] (unchecked), [x]/[X] (checked)
  /// Returns (checked, remainingContent)
  (bool?, String?) _parseTaskCheckbox(String content) {
    if (content.length >= 4) {
      if (content.startsWith("[ ] ")) {
        return (false, _skipNChars(content, 4));
      }
      if (content.startsWith("[x] ") || content.startsWith("[X] ")) {
        return (true, _skipNChars(content, 4));
      }
    }

    // Handle case without trailing space (end of line)
    if (content == "[ ]") return (false, "");
    if (content == "[x]" || content == "[X]") return (true, "");

    return (null, content);
  }

  Heading? _tryParseSetextHeading(int start) {
    final saved = scanner.position;
    final leading = _readLeadingTrivia();

    // Read content line
    final content = scanner.readLine();
    if (content.trim().isEmpty) return null;

    if (scanner.peek == '\n') {
      scanner.advance(1);
    } else {
      return null; // Must have another line
    }

    // Check for setext underline
    scanner.skipSpaces();
    final underlineChar = scanner.peek;
    if (underlineChar != '=' && underlineChar != '-') {
      scanner.restore(saved);
      return null;
    }
    final level = underlineChar == '=' ? 1 : 2;
    final underlineCount = scanner.countChar(underlineChar!);
    if (underlineCount < 1) return null;
    scanner.advance(underlineCount);

    // Rest of line must be empty
    scanner.skipSpaces();
    if ((scanner.peek != '\n') && !scanner.isEof) {
      scanner.restore(saved);
      return null;
    }
    if (scanner.peek == '\n') scanner.advance(1);

    final contentStr = content.trim();
    final children = parseInlines(contentStr, strict);

    return Heading(
      level: level,
      style: HeadingStyle.setext,
      children: children,
      closingHashes: 0,
      span: Span(start, scanner.position),
      leadingTrivia: leading,
      trailingTrivia: Trivia.empty(),
    );
  }

  static const List<String> _htmlBlockTags = [
    "address",
    "article",
    "aside",
    "base",
    "basefont",
    "blockquote",
    "body",
    "caption",
    "center",
    "col",
    "colgroup",
    "dd",
    "details",
    "dialog",
    "dir",
    "div",
    "dl",
    "dt",
    "fieldset",
    "figcaption",
    "figure",
    "footer",
    "form",
    "frame",
    "frameset",
    "h1",
    "h2",
    "h3",
    "h4",
    "h5",
    "h6",
    "head",
    "header",
    "hr",
    "html",
    "iframe",
    "legend",
    "li",
    "link",
    "main",
    "menu",
    "menuitem",
    "nav",
    "noframes",
    "ol",
    "optgroup",
    "option",
    "p",
    "param",
    "search",
    "section",
    "summary",
    "table",
    "tbody",
    "td",
    "tfoot",
    "th",
    "thead",
    "title",
    "tr",
    "track",
    "ul",
  ];

  bool _isHtmlBlockTag(String tag) {
    final lower = tag.toLowerCase();
    return _htmlBlockTags.contains(lower);
  }

  HtmlBlock? _tryParseHtmlBlock(int start) {
    final saved = scanner.position;
    final leading = _readLeadingTrivia();

    // HTML blocks must start with <
    if (scanner.peek != '<') {
      scanner.restore(saved);
      return null;
    }

    final peekPos = scanner.position;
    scanner.advance(1); // skip '<'

    // Check for closing tag </tag>
    final isClosing = scanner.peek == '/';
    if (isClosing) scanner.advance(1);

    // Read tag name
    final tagBuf = StringBuffer();
    while (!scanner.isEof) {
      final c = scanner.peek;
      if (c != null &&
          ((c.codeUnitAt(0) >= 65 && c.codeUnitAt(0) <= 90) || // A-Z
              (c.codeUnitAt(0) >= 97 && c.codeUnitAt(0) <= 122) || // a-z
              (c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57))) {
        // 0-9
        tagBuf.write(c);
        scanner.advance(1);
      } else {
        break;
      }
    }

    final tagName = tagBuf.toString();
    if (tagName.isEmpty || !_isHtmlBlockTag(tagName)) {
      scanner.restore(saved);
      return null;
    }

    // Restore to after initial '<'
    scanner.restore(peekPos);

    final contentBuf = StringBuffer();

    while (!scanner.isEof) {
      final line = scanner.readLine();
      contentBuf.write(line);
      if (scanner.peek == '\n') {
        contentBuf.write('\n');
        scanner.advance(1);
      }

      if (scanner.isBlankLine()) {
        break;
      }
    }

    return HtmlBlock(
      html: contentBuf.toString(),
      span: Span(start, scanner.position),
      leadingTrivia: leading,
      trailingTrivia: Trivia.empty(),
    );
  }

  Block? _tryParseFootnoteDefinition(int start) {
    final saved = scanner.position;
    final leading = _readLeadingTrivia();

    // Must start with [^
    if (scanner.peek != '[') {
      scanner.restore(saved);
      return null;
    }
    scanner.advance(1);
    if (scanner.peek != '^') {
      scanner.restore(saved);
      return null;
    }
    scanner.advance(1);

    // Read label (alphanumeric, -, _)
    final labelBuf = StringBuffer();
    while (!scanner.isEof) {
      final c = scanner.peek;
      if (c == ']') break;
      if (c != null &&
          ((c.codeUnitAt(0) >= 65 && c.codeUnitAt(0) <= 90) || // A-Z
              (c.codeUnitAt(0) >= 97 && c.codeUnitAt(0) <= 122) || // a-z
              (c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57) || // 0-9
              c == '-' ||
              c == '_')) {
        labelBuf.write(c);
        scanner.advance(1);
      } else {
        scanner.restore(saved);
        return null;
      }
    }

    final label = labelBuf.toString();
    if (label.isEmpty) {
      scanner.restore(saved);
      return null;
    }

    scanner.advance(1); // skip ']'
    if (scanner.peek != ':') {
      scanner.restore(saved);
      return null;
    }
    scanner.advance(1);

    // Skip optional space after :
    if (scanner.peek == ' ') scanner.advance(1);

    // Read first line
    final contentBuf = StringBuffer();
    final firstLine = scanner.readLine();
    contentBuf.write(firstLine);
    if (scanner.peek == '\n') scanner.advance(1);

    // Continuation lines (indented at least 2 spaces)
    while (!scanner.isEof) {
      final lineStart = scanner.position;
      final indent = scanner.skipSpaces();

      if (scanner.isBlankLine()) {
        contentBuf.write('\n');
        if (scanner.peek == '\n') scanner.advance(1);
        continue;
      }

      if (indent >= 2) {
        // continuation line
        contentBuf.write('\n');
        final line = scanner.readLine();
        contentBuf.write(line);
        if (scanner.peek == '\n') scanner.advance(1);
      } else {
        scanner.restore(lineStart);
        break;
      }
    }

    // Parse content as blocks
    final content = contentBuf.toString();
    final innerScanner = Scanner(content);
    final innerParser = _BlockParser(innerScanner, strict);
    final innerResult = innerParser.parseDocument();

    return FootnoteDefinition(
      label: label,
      children: innerResult.document.children,
      span: Span(start, scanner.position),
      leadingTrivia: leading,
      trailingTrivia: Trivia.empty(),
    );
  }

  LinkDefinition? _tryParseLinkDefinition(int start) {
    final saved = scanner.position;
    scanner.skipSpaces();

    // Must start with [
    if (scanner.peek != '[') return null;
    scanner.advance(1);

    // Read label
    final labelBuf = StringBuffer();
    while (!scanner.isEof) {
      final c = scanner.peek;
      if (c == ']') break;
      if (c == '\n' || c == null) {
        scanner.restore(saved);
        return null;
      }
      labelBuf.write(c);
      scanner.advance(1);
    }

    scanner.advance(1); // skip ']'
    if (scanner.peek != ':') {
      scanner.restore(saved);
      return null;
    }
    scanner.advance(1);

    // Skip whitespace
    scanner.skipSpaces();
    if (scanner.peek == '\n') {
      scanner.advance(1);
      scanner.skipSpaces();
    }

    // Read URL
    String url;
    if (scanner.peek == '<') {
      scanner.advance(1);
      final urlBuf = StringBuffer();
      while (!scanner.isEof && scanner.peek != '>') {
        final c = scanner.consume();
        if (c != null) urlBuf.write(c);
      }
      if (scanner.peek == '>') scanner.advance(1);
      url = urlBuf.toString();
    } else {
      final urlBuf = StringBuffer();
      while (!scanner.isEof) {
        final c = scanner.peek;
        if (c == ' ' || c == '\t' || c == '\n' || c == null) break;
        urlBuf.write(c);
        scanner.advance(1);
      }
      url = urlBuf.toString();
    }

    scanner.skipSpaces();

    // Optional title
    String title = '';
    final quote = scanner.peek;
    if (quote == '"' || quote == "'") {
      scanner.advance(1);
      final titleBuf = StringBuffer();
      while (!scanner.isEof && scanner.peek != quote) {
        final c = scanner.consume();
        if (c != null) titleBuf.write(c);
      }
      if (scanner.peek == quote) scanner.advance(1);
      title = titleBuf.toString();
    }

    // Skip rest of line
    scanner.skipLine();

    final def = LinkDefinition(
      label: labelBuf.toString().toLowerCase(),
      url: url,
      title: title,
      span: Span(start, scanner.position),
    );

    definitions.add(def);
    return def;
  }

  Block? _parseParagraph(int start) {
    final leading = _readLeadingTrivia();
    final contentBuf = StringBuffer();
    bool first = true;

    while (!scanner.isEof) {
      if (scanner.isBlankLine()) break;

      // Check for block-level interrupts
      final saved = scanner.position;
      scanner.skipSpaces();

      switch (scanner.peek) {
        case '#':
        case '>':
          scanner.restore(saved);
          if (first) return null; else break;
        case '`':
          if (scanner.peekAt(1) == '`' && scanner.peekAt(2) == '`') {
            scanner.restore(saved);
            if (first) return null; else break;
          }
          break;
        case '~':
          if (scanner.peekAt(1) == '~' && scanner.peekAt(2) == '~') {
            scanner.restore(saved);
            if (first) return null; else break;
          }
          break;
        case '-':
        case '*':
        case '_':
          if (_tryParseThematicBreak(saved) != null) {
            scanner.restore(saved);
            if (first) return null; else break;
          }
          scanner.restore(saved);
          if (_detectListMarker() != null) {
            if (first) return null; else break;
          }
          break;
        default:
          final c = scanner.peek;
          if (c != null && c.contains(RegExp(r"[0-9]"))) {
            scanner.restore(saved);
            if (_detectListMarker() != null) {
              if (first) return null; else break;
            }
          }
          break;
      }
      scanner.restore(saved);

      if (!first) contentBuf.write('\n');

      final lineStart = scanner.position;
      final line = scanner.readLine();
      // If the line is a fence opener, stop paragraph before it
      final trimmedLeft = line.trimLeft();
      if (trimmedLeft.startsWith('```') || trimmedLeft.startsWith('~~~')) {
        scanner.restore(lineStart);
        break;
      }
      
      contentBuf.write(line);
      first = false;

      if (scanner.peek == '\n') scanner.advance(1);
    }

    final content = contentBuf.toString();
    if (content.trim().isEmpty) return null;

    final children = parseInlines(content, strict);

    return Paragraph(
      children: children,
      span: Span(start, scanner.position),
      leadingTrivia: leading,
      trailingTrivia: Trivia.empty(),
    );
  }

  Block? _tryParseTable(int start) {
    final saved = scanner.position;
    final leading = _readLeadingTrivia();

    // First line must be a potential header row (contains |)
    final headerLine = scanner.readLine();
    if (!headerLine.contains('|')) {
      scanner.restore(saved);
      return null;
    }
    if (scanner.peek == '\n') scanner.advance(1);

    // Second line must be separator row (contains | and -)
    final separatorLine = scanner.readLine();
    if (!separatorLine.contains('|') || !separatorLine.contains('-')) {
      scanner.restore(saved);
      return null;
    }

    // Parse alignments from separator row
    final alignments = _parseTableAlignments(separatorLine);
    if (alignments.isEmpty) {
      scanner.restore(saved);
      return null;
    }

    // Count header columns - must match separator columns for valid table
    final headerCells = _splitTableCells(headerLine);
    final headerColCount = headerCells.where((c) => c.trim().isNotEmpty).length;
    if (headerColCount != alignments.length) {
      // Column count mismatch - not a valid table
      scanner.restore(saved);
      return null;
    }
    if (scanner.peek == '\n') scanner.advance(1);

    // Parse header cells
    final header = _parseTableRow(headerLine, alignments.length, strict: strict);

    // Parse data rows
    final rows = <List<TableCell>>[];
    while (!scanner.isEof && !scanner.isBlankLine()) {
      final rowStart = scanner.position;
      final rowLine = scanner.readLine();
      if (!rowLine.contains('|')) {
        scanner.restore(rowStart);
        break;
      }
      rows.add(_parseTableRow(rowLine, alignments.length, strict: strict));
      if (scanner.peek == '\n') scanner.advance(1);
    }

    return Table(
      header: header,
      alignments: alignments,
      rows: rows,
      span: Span(start, scanner.position),
      leadingTrivia: leading,
      trailingTrivia: Trivia.empty(),
    );
  }

  List<TableAlign> _parseTableAlignments(String line) {
    final alignments = <TableAlign>[];
    final cells = _splitTableCells(line);

    for (final cell in cells) {
      final trimmed = cell.trim();
      if (trimmed.isEmpty) continue;

      final hasLeftColon = trimmed.startsWith(':');
      final hasRightColon = trimmed.endsWith(':');

      // Check for at least one dash and invalid chars
      bool hasDash = false;
      for (var c in trimmed.split('')) {
        if (c == '-') {
          hasDash = true;
        } else if (c == ':') {
          // Allowed
        } else {
          // Invalid character
          return [];
        }
      }
      if (!hasDash) return [];

      final align = hasLeftColon && hasRightColon
          ? TableAlign.center
          : hasLeftColon
          ? TableAlign.left
          : hasRightColon
          ? TableAlign.right
          : TableAlign.none;
      alignments.add(align);
    }

    return alignments;
  }

  List<TableCell> _parseTableRow(String line, int expectedCols, {required bool strict}) {
    final cells = <TableCell>[];
    final rawCells = _splitTableCells(line);

    for (var i = 0; i < rawCells.length && i < expectedCols; i++) {
      final content = rawCells[i].trim();
      final children = parseInlines(content, strict);
      cells.add(TableCell(children: children, span: Span(0, content.length)));
    }

    // Pad with empty cells if needed
    while (cells.length < expectedCols) {
      cells.add(TableCell(children: [], span: Span(0, 0)));
    }

    return cells;
  }

  List<String> _splitTableCells(String line) {
    final cells = <String>[];
    final buf = StringBuffer();
    bool inEscape = false;

    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (c == '\\' && !inEscape) {
        inEscape = true;
        buf.write('\\');
      } else if (c == '|' && !inEscape) {
        cells.add(buf.toString());
        buf.clear();
      } else {
        inEscape = false;
        buf.write(c);
      }
    }

    // Add last cell
    final last = buf.toString();
    if (last.trim().isNotEmpty) cells.add(last);

    // Remove leading empty cell if exists
    if (cells.isNotEmpty && cells.first.trim().isEmpty) {
      cells.removeAt(0);
    }

    return cells;
  }

  Frontmatter? tryParseFrontmatter(Scanner scanner) {
    final start = scanner.position;

    // Must start at beginning of document
    if (start != 0) return null;

    // Check opening ---
    if (!scanner.matches('---')) return null;
    scanner.advance(3);

    // Skip to end of line
    scanner.skipSpaces();
    if (!(scanner.peek == '\n' || scanner.isEof)) {
      scanner.restore(start);
      return null;
    }
    if (scanner.peek == '\n') scanner.advance(1);

    // Read YAML content until closing ---
    final yamlBuf = StringBuffer();
    var foundClosing = false;
    while (!scanner.isEof) {
      if (scanner.matches('---')) {
        scanner.advance(3);
        scanner.skipSpaces();
        if (scanner.peek == '\n' || scanner.isEof) {
          if (scanner.peek == '\n') scanner.advance(1);
          foundClosing = true;
          break;
        }
        // Not a valid closing, treat as content
        yamlBuf.write('---');
      } else {
        final line = scanner.readLine();
        yamlBuf.write(line);
        if (scanner.peek == '\n') {
          yamlBuf.write('\n');
          scanner.advance(1);
        }
      }
    }

    if (!foundClosing) {
      scanner.restore(start);
      return null;
    }

    final raw = yamlBuf.toString();
    final entries = parseSimpleYaml(raw);
    return Frontmatter(raw: raw, entries: Map.fromEntries(entries), span: Span(start, scanner.position));
  }

  List<MapEntry<String, String>> parseSimpleYaml(String yaml) {
    final entries = <MapEntry<String, String>>[];
    final lines = yaml.split('\n');

    for (var line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;

      final colonIdx = trimmed.indexOf(':');
      if (colonIdx == -1) continue;

      var key = trimmed.substring(0, colonIdx).trim();
      var value = trimmed.substring(colonIdx + 1).trim();

      // Remove quotes if present
      if ((value.startsWith('"') && value.endsWith('"')) || (value.startsWith("'") && value.endsWith("'"))) {
        value = value.substring(1, value.length - 1);
      }

      entries.add(MapEntry(key, value));
    }

    return entries;
  }

  Trivia _readLeadingTrivia() {
    final start = scanner.position;
    final count = scanner.skipSpaces();

    if (count > 0) {
      return Trivia(scanner.substring(start, start + count));
    } else {
      return Trivia.empty();
    }
  }

  Trivia _readTrailingTrivia() {
    final start = scanner.position;

    scanner.skipSpaces();

    if (scanner.peek == '\n') {
      scanner.advance(1);
    }

    if (scanner.position > start) {
      return Trivia(scanner.substring(start, scanner.position));
    } else {
      return Trivia.empty();
    }
  }
}

sealed class _ListMarkerKind {
  const _ListMarkerKind();
}

final class _BulletMarkerKind extends _ListMarkerKind {
  final BulletMarker marker;

  const _BulletMarkerKind(this.marker);
}

final class _OrderedMarkerKind extends _ListMarkerKind {
  final int startNum;
  final OrderedDelimiter delimiter;

  const _OrderedMarkerKind(this.startNum, this.delimiter);
}
