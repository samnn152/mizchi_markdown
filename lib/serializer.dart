import 'package:mizchi_markdown/types.dart';

extension DocumentSerialzer on Document {
  String serialize() {
    final buf = StringBuffer();

    if (frontmatter != null) {
      frontmatter!._serialize(buf);
    }

    bool first = true;

    for (final block in children) {
      if (block is BlankLines) continue;

      if (!first) {
        buf.write("\n");
      }

      first = false;
      block._serialize(buf);
    }

    return buf.toString();
  }
}

extension on Frontmatter {
  void _serialize(StringBuffer buf) {
    buf.write("---\n");
    buf.write(raw);
    if (!raw.endsWith("\n")) {
      buf.write("\n");
    }
    buf.write("---\n");
  }
}

extension on Block {
  void _serialize(StringBuffer buf) {
    switch (this) {
      case ThematicBreak():
        buf.write("***\n");
      case Heading(level: final level, style: final style, children: final children):
        if (style == HeadingStyle.atx) {
          buf.write("#" * level);
          if (children.isNotEmpty) {
            buf.write(" ");
            for (final inline in children) {
              inline._serialize(buf);
            }
          }
        } else {
          for (final inline in children) {
            inline._serialize(buf);
          }
          buf.write("\n");
          String underlineChar = level == 1 ? "=" : "-";
          buf.write(underlineChar * 3);
          buf.write('\n');
        }
      case Paragraph(children: final children):
        for (final inline in children) {
          inline._serialize(buf);
        }
        buf.write("\n");
      case FencedCode(info: final info, code: final code):
        final fenceLen = _calculateFenceLength(code);
        buf.write('`' * fenceLen);
        if (info.isNotEmpty) {
          buf.write(info);
        }
        buf.write('\n');
        buf.write(code);
        if (code.isNotEmpty && !code.endsWith("\n")) {
          buf.write('\n');
        }
        buf.write('`' * fenceLen);
        buf.write('\n');
      case IndentedCode(code: final code):
        final fenceLen = _calculateFenceLength(code);
        buf.write('`' * fenceLen);
        buf.write('\n');
        buf.write(code);
        if (code.isNotEmpty && !code.endsWith("\n")) {
          buf.write('\n');
        }
        buf.write('`' * fenceLen);
        buf.write('\n');
      case Blockquote(children: final children):
        for (final child in children) {
          final childBuf = StringBuffer();
          child._serialize(childBuf);
          final childStr = childBuf.toString();
          for (final line in childStr.split("\n")) {
            if (line.isNotEmpty) {
              buf.write("> ");
              buf.write(line);
              buf.write('\n');
            }
          }
        }
      case BulletList(items: final items):
        items._serialize(buf, 0);
      case OrderedList(items: final items, start: final start):
        items._serialize(buf, 0, start);
      case HtmlBlock(html: final html):
        buf.write(html);
        if (!html.endsWith("\n")) {
          buf.write("\n");
        }
      case Table(
        header: final header,
        alignments: final alignments,
        rows: final rows,
        leadingTrivia: final leadingTrivia,
        trailingTrivia: final trailingTrivia,
      ):
        buf.write(leadingTrivia.content);
        buf.write('|');
        for (final cell in header) {
          buf.write(" ");
          for (final inline in cell.children) {
            inline._serialize(buf);
          }
          buf.write(" |");
        }
        for (final align in alignments) {
          switch (align) {
            case TableAlign.left:
              buf.write(" :-- |");
            case TableAlign.center:
              buf.write(" :-: |");
            case TableAlign.right:
              buf.write(" --: |");
            case TableAlign.none:
              buf.write(" --- |");
          }
        }
        buf.write("\n");
        for (final row in rows) {
          buf.write("|");
          for (final cell in row) {
            buf.write(" ");
            for (final inline in cell.children) {
              switch (inline) {
                case Text(content: final content):
                  buf.write(content.replaceAll("|", "\\|"));
                default:
                  inline._serialize(buf);
              }
            }
            buf.write(" |");
          }
          buf.write("\n");
        }
        buf.write(trailingTrivia.content);
      case BlankLines(count: final count):
        buf.write('\n' * count);
      case FootnoteDefinition(
        label: final label,
        children: final children,
        leadingTrivia: final leadingTrivia,
        trailingTrivia: final trailingTrivia,
      ):
        buf.write(leadingTrivia.content);
        buf.write("[^");
        buf.write(label);
        buf.write("]: ");

        bool first = true;
        for (final child in children) {
          if (!first) {
            buf.write("\n   ");
          }
          final childBuf = StringBuffer();
          child._serialize(childBuf);
          final childStr = childBuf.toString().replaceAll(RegExp(r"\n+$"), "");
          buf.write(childStr);
          first = false;
        }
        buf.write("\n");
        buf.write(trailingTrivia.content);
    }
  }

  int _calculateFenceLength(String code) {
    int fenceLen = 3;
    int count = 0;

    for (var i = 0; i < code.length; i++) {
      if (code.codeUnitAt(i) == '`'.codeUnitAt(0)) {
        count++;
      } else {
        if (count >= fenceLen) {
          fenceLen = count + 1;
        }
        count = 0;
      }
    }

    // Check final run of backticks
    if (count >= fenceLen) {
      fenceLen = count + 1;
    }

    return fenceLen;
  }
}

extension InlineSerialize on Inline {
  void _serialize(StringBuffer buf) {
    switch (this) {
      case Text n:
        buf.write(n.content);

      case SoftBreak _:
        buf.write('\n');

      case HardBreak _:
        buf.write("\\\n");

      case Emphasis n:
        buf.write('*');
        for (final inline in n.children) {
          inline._serialize(buf);
        }
        if (n.closed) buf.write('*');

      case Strong n:
        buf.write('**');
        for (final inline in n.children) {
          inline._serialize(buf);
        }
        if (n.closed) buf.write('**');

      case Strikethrough n:
        buf.write('~~');
        for (final inline in n.children) {
          inline._serialize(buf);
        }
        buf.write('~~');

      case Code n:
        final backticks = _calcCodeSpanBackticks(n.content);
        buf.write('`' * backticks);

        final needsPadding =
            n.content.isNotEmpty &&
            (n.content.codeUnitAt(0) == '`'.codeUnitAt(0) ||
                n.content.codeUnitAt(n.content.length - 1) == '`'.codeUnitAt(0));

        if (needsPadding) {
          buf.write(' ');
        }

        buf.write(n.content);

        if (needsPadding) {
          buf.write(' ');
        }

        buf.write('`' * backticks);

      case Link n:
        buf.write('[');
        for (final inline in n.children) {
          inline._serialize(buf);
        }
        buf.write('](');
        buf.write(n.url);
        if (n.title.isNotEmpty) {
          buf.write(' "');
          buf.write(n.title);
          buf.write('"');
        }
        buf.write(')');

      case RefLink n:
        buf.write('[');
        for (final inline in n.children) {
          inline._serialize(buf);
        }
        buf.write('][');
        buf.write(n.label);
        buf.write(']');

      case Autolink n:
        buf.write('<');
        buf.write(n.url);
        buf.write('>');

      case Image n:
        buf.write('![');
        buf.write(n.alt);
        buf.write('](');
        buf.write(n.url);
        if (n.title.isNotEmpty) {
          buf.write(' "');
          buf.write(n.title);
          buf.write('"');
        }
        buf.write(')');

      case RefImage n:
        buf.write('![');
        buf.write(n.alt);
        buf.write('][');
        buf.write(n.label);
        buf.write(']');

      case HtmlInline n:
        buf.write(n.html);

      case FootnoteReference n:
        buf.write('[^');
        buf.write(n.label);
        buf.write(']');
    }
  }

  int _calcCodeSpanBackticks(String content) {
    // bit N set => tồn tại run backtick dài N
    int runMask = 0; // UInt64 giả lập bằng int (Dart int là arbitrary precision)
    int maxRun = 0;
    int currentRun = 0;

    for (var i = 0; i < content.length; i++) {
      if (content.codeUnitAt(i) == '`'.codeUnitAt(0)) {
        currentRun++;
      } else if (currentRun > 0) {
        if (currentRun <= 63) {
          runMask |= (1 << currentRun);
        }
        if (currentRun > maxRun) {
          maxRun = currentRun;
        }
        currentRun = 0;
      }
    }

    // flush run cuối
    if (currentRun > 0) {
      if (currentRun <= 63) {
        runMask |= (1 << currentRun);
      }
      if (currentRun > maxRun) {
        maxRun = currentRun;
      }
    }

    // tìm N nhỏ nhất chưa xuất hiện
    int n = 1;
    while (n <= 63 && (runMask & (1 << n)) != 0) {
      n++;
    }

    // nếu vượt 63 → dùng maxRun + 1
    return n > 63 ? maxRun + 1 : n;
  }
}

extension on List<ListItem> {
  void _serialize(StringBuffer buf, int indent, [int? start]) {
    int? num = start;

    for (final item in this) {
      buf.write(' ' * indent);
      buf.write(num == null ? "* " : "$num. ");

      switch (item.checked) {
        case true:
          buf.write("[x] ");
        case false:
          buf.write("[ ] ");
        case null:
      }

      bool firstBlock = true;
      for (final child in item.children) {
        switch (child) {
          case Paragraph(children: final paraChildren):
            for (final paraChild in paraChildren) {
              paraChild._serialize(buf);
            }
            buf.write("\n");
            firstBlock = false;
          case BulletList(items: final nestedItems):
            if (firstBlock) {
              buf.write("\n");
            }
            nestedItems._serialize(buf, indent + (start == null ? 2 : 3));
          case OrderedList(items: final nestedItems, start: final nestedStart):
            if (start == null) break;
            if (firstBlock) {
              buf.write("\n");
            }
            nestedItems._serialize(buf, indent + 3, nestedStart);
          default:
            child._serialize(buf);
            firstBlock = false;
        }
      }

      if (firstBlock) {
        buf.write("\n");
      }

      if (num != null) num++;
    }
  }
}

extension on List<LinkDefinition> {
  String serialize() {
    final buf = StringBuffer();
    for (final def in this) {
      buf.write('[');
      buf.write(def.label);
      buf.write(']: ');
      buf.write(def.url);
      if (def.title.isNotEmpty) {
        buf.write(" \"");
        buf.write(def.title);
        buf.write("\"");
      }
      buf.write("\n");
    }
    return buf.toString();
  }
}
