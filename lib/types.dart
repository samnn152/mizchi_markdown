class Span {
  final int from;
  final int to;

  const Span(this.from, this.to);
  const Span.empty() : from = 0, to = 0;

  @override
  bool operator ==(Object other) => other is Span && from == other.from && to == other.to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => "Span(from=$from, to=$to)";
}

enum EmphasisMarker { asterisk, underscore }

enum FenceMarker { backtick, tilde }

enum BulletMarker { dash, asterisk, plus }

enum OrderedDelimiter { dot, paren }

enum HeadingStyle { atx, setext }

class Trivia {
  final String content;

  const Trivia(this.content);

  const Trivia.empty() : content = "";

  @override
  bool operator ==(Object other) {
    return other is Trivia && content == other.content;
  }

  @override
  int get hashCode => content.hashCode;

  @override
  String toString() => "Trivia($content)";
}

class Document {
  final Frontmatter? frontmatter;
  final List<Block> children;
  final Span span;

  const Document({this.children = const [], this.frontmatter, this.span = const Span.empty()});
}

class Frontmatter {
  final String raw;
  final Map<String, String> entries;
  final Span span;

  const Frontmatter({required this.raw, this.entries = const {}, this.span = const Span.empty()});
}

sealed class Block {
  Span span;
  Trivia leadingTrivia;
  Trivia trailingTrivia;

  Block({
    this.span = const Span.empty(),
    this.leadingTrivia = const Trivia.empty(),
    this.trailingTrivia = const Trivia.empty(),
  });
}

class ThematicBreak extends Block {
  String marker;
  int count;

  ThematicBreak({
    this.marker = "",
    this.count = 0,
    super.span = const Span.empty(),
    super.leadingTrivia = const Trivia.empty(),
    super.trailingTrivia = const Trivia.empty(),
  });
}

class Heading extends Block {
  int level;
  HeadingStyle style;
  List<Inline> children;
  int closingHashes;

  Heading({
    this.level = 1,
    this.style = HeadingStyle.atx,
    this.children = const [],
    this.closingHashes = 0,
    super.span = const Span.empty(),
    super.leadingTrivia = const Trivia.empty(),
    super.trailingTrivia = const Trivia.empty(),
  });
}

class Paragraph extends Block {
  List<Inline> children;

  Paragraph({
    this.children = const [],
    super.span = const Span.empty(),
    super.leadingTrivia = const Trivia.empty(),
    super.trailingTrivia = const Trivia.empty(),
  });
}

class FencedCode extends Block {
  FenceMarker fenceMarker;
  int fenceLength;
  String info;
  String code;
  int indent;

  FencedCode({
    this.fenceMarker = FenceMarker.backtick,
    this.fenceLength = 3,
    this.info = "",
    this.code = "",
    this.indent = 0,
    super.span = const Span.empty(),
    super.leadingTrivia = const Trivia.empty(),
    super.trailingTrivia = const Trivia.empty(),
  });
}

class IndentedCode extends Block {
  String code;

  IndentedCode({
    this.code = "",

    super.span = const Span.empty(),
    super.leadingTrivia = const Trivia.empty(),
    super.trailingTrivia = const Trivia.empty(),
  });
}

class Blockquote extends Block {
  List<Block> children;

  Blockquote({
    this.children = const [],

    super.span = const Span.empty(),
    super.leadingTrivia = const Trivia.empty(),
    super.trailingTrivia = const Trivia.empty(),
  });
}

class BulletList extends Block {
  BulletMarker marker;
  bool tight;
  List<ListItem> items;

  BulletList({
    this.marker = BulletMarker.asterisk,
    this.tight = false,
    this.items = const [],
    super.span = const Span.empty(),
    super.leadingTrivia = const Trivia.empty(),
    super.trailingTrivia = const Trivia.empty(),
  });
}

class OrderedList extends Block {
  int start;
  OrderedDelimiter delimiter;
  bool tight;
  List<ListItem> items;

  OrderedList({
    this.start = 0,
    this.delimiter = OrderedDelimiter.dot,
    this.tight = false,
    this.items = const [],

    super.span = const Span.empty(),
    super.leadingTrivia = const Trivia.empty(),
    super.trailingTrivia = const Trivia.empty(),
  });
}

class HtmlBlock extends Block {
  String html;

  HtmlBlock({
    this.html = "",

    super.span = const Span.empty(),
    super.leadingTrivia = const Trivia.empty(),
    super.trailingTrivia = const Trivia.empty(),
  });
}

class Table extends Block {
  List<TableCell> header;
  List<TableAlign> alignments;
  List<List<TableCell>> rows;

  Table({
    this.header = const [],
    this.alignments = const [],
    this.rows = const [],

    super.span = const Span.empty(),
    super.leadingTrivia = const Trivia.empty(),
    super.trailingTrivia = const Trivia.empty(),
  });
}

class BlankLines extends Block {
  int count;

  BlankLines({this.count = 0, super.span = const Span.empty()})
    : super(leadingTrivia: const Trivia.empty(), trailingTrivia: const Trivia.empty());
}

class FootnoteDefinition extends Block {
  String label;
  List<Block> children;

  FootnoteDefinition({
    this.label = "",
    this.children = const [],

    super.span = const Span.empty(),
    super.leadingTrivia = const Trivia.empty(),
    super.trailingTrivia = const Trivia.empty(),
  });
}

class ListItem {
  final List<Block> children;
  final bool? checked;
  final int markerOffset;
  final int contentOffset;
  final Span span;

  const ListItem({
    this.children = const [],
    this.checked,
    this.markerOffset = 0,
    this.contentOffset = 0,
    this.span = const Span.empty(),
  });
}

class TableCell {
  final List<Inline> children;
  final Span span;

  const TableCell({this.children = const [], this.span = const Span.empty()});
}

enum TableAlign { left, center, right, none }

abstract class Inline {
  Span span;

  Inline({required this.span});
}

class Text extends Inline {
  String content;

  Text({required this.content, required super.span});
}

class SoftBreak extends Inline {
  SoftBreak({required super.span});
}

class HardBreak extends Inline {
  HardBreakStyle style;

  HardBreak({required this.style, required super.span});
}

class Emphasis extends Inline {
  EmphasisMarker marker;
  List<Inline> children;
  bool closed;

  Emphasis({required this.marker, required this.children, this.closed = true, required super.span});
}

class Strong extends Inline {
  EmphasisMarker marker;
  List<Inline> children;
  bool closed;

  Strong({required this.marker, required this.children, this.closed = true, required super.span});
}

class Strikethrough extends Inline {
  List<Inline> children;

  Strikethrough({required this.children, required super.span});
}

class Code extends Inline {
  String content;
  int backtickCount;

  Code({required this.content, required this.backtickCount, required super.span});
}

class Link extends Inline {
  List<Inline> children;
  String url;
  String title;

  Link({required this.children, required this.url, required this.title, required super.span});
}

class RefLink extends Inline {
  List<Inline> children;
  String label;

  RefLink({required this.children, required this.label, required super.span});
}

class Autolink extends Inline {
  String url;
  bool isEmail;

  Autolink({required this.url, required this.isEmail, required super.span});
}

class Image extends Inline {
  String alt;
  String url;
  String title;

  Image({required this.alt, required this.url, required this.title, required super.span});
}

class RefImage extends Inline {
  String alt;
  String label;

  RefImage({required this.alt, required this.label, required super.span});
}

class HtmlInline extends Inline {
  String html;

  HtmlInline({required this.html, required super.span});
}

class FootnoteReference extends Inline {
  String label;

  FootnoteReference({required this.label, required super.span});
}

enum HardBreakStyle { twoSpaces, backslash }

class LinkDefinition {
  final String label;
  final String url;
  final String title;
  final Span span;

  const LinkDefinition({
    this.label = "",
    this.url = "",
    this.title = "",
    this.span = const Span.empty()
  });
}
